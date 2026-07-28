---
name: bb-find-module-deps
description: "扫描 RTL 目录提取模块层次依赖，拓扑排序后写 file_list.f（叶模块在前，top 在最后），供 Genus/Xcelium 使用。触发场景：(1) bba-guru-rtl 生成 RTL 后生成 file_list；(2) 显式 /bb-find-module-deps。"
user-invocable: true
---

# bb-find-module-deps

## 职责

**消费一份已有的 source manifest / file list**（不自行做文件系统递归发现），构建 module → file 映射 + module instantiation 图，Kahn 拓扑排序，写拓扑序 `file_list.f`（叶模块在前、top 在最后）。输入清单本身可含功能子文件夹路径 `rtl/<unit>/*.sv`；本 skill 解析清单内每个文件的 module/instantiation 并排序。

> **真实行为说明**：`scripts/run_filelist.py` 读取**传入的** file list（`_resolve_files` 解析清单里列出的 `.v/.sv` 路径），而不是对 `rtl/**` 做递归 glob。若上游需要"扫描目录得到清单"，那一步由 `bba-guru-rtl` / `render_filelist_py` 完成并把清单交给本 skill；本 skill 的职责是**排序 + 一致性检查**。

**重复定义与未解析实例必须显式上报（不再 first-wins 静默）**：
- 同一 module 名在多个文件中定义 → 输出 `duplicate_modules: [{module, files[]}]`（拓扑排序仍用 first-wins，但重复被显式列为 warning）。
- 被实例化但在清单内任何文件都找不到定义的 module → 输出 `unresolved_modules: [{module, instantiated_in[]}]`。
- 二者汇总进 `warnings[]`；**exit 行为不变**（仅依赖环 `status:error` 才是致命，duplicate/unresolved 为非致命 warning，交由 `bba-guru-rtl` 决策）。

**Tool-agnostic** — 与开源 Babel harness 共享同一规格。文件清单格式是纯文本（`+incdir+` / `+define+` / 拓扑序 `.sv` 路径），Cadence Genus（`read_hdl -f`）与 Xcelium（`xrun -f`）均直接消费，也可被开源 Yosys/Verilator 以同类 filelist 方式消费；本 skill 不调用任何 EDA 工具，仅在 RTL 文本上做语法解析。

- 调用者：`bba-guru-rtl`（Cadence harness 的 RTL orchestrator）
- 下游：`bb-check-lint`（JasperGold checklint）、`bb-invoke-genus`（综合）、`bb-invoke-xcelium`（仿真）— 三者均按 `file_list.f` 顺序读取 RTL
- 禁止使用：Task / Agent / Skill

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| rtl_dir | path | true | — | `designs/<name>/rtl/` |
| top_module | string | true | — | 顶层名 |
| design_name | string | true | — | 用于 `rtl_artifact.schema.json` 的 `design_name` 字段 |
| include_dirs | list[path] | false | `[]` | `+incdir+` 列表 |
| defines | list[str] | false | `[]` | `+define+KEY=VAL` |
| stamp | string | false | `<auto>` | 产物时间戳 |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/file_list.f` |
| `script_path` | `designs/<name>/rtl/gen_filelist_<stamp>.py` |
| `module_count` | int |
| `top_module` | str |
| `order` | list[str]（拓扑序模块名，叶在前 top 在后） |
| `valid` | bool |
| `error` | string\|null |

`file_list.f` 同时是 `rtl_artifact.schema.json` 的 `file_list` 必填字段（见 `.claude/schemas/rtl_artifact.schema.json`），由 `bba-guru-rtl` 写入 rtl artifact。

## 4-Phase 执行

### Phase 1 — render_filelist_py

`scripts/render_filelist_py.py` 生成 Python 分析脚本：

```python
# 优先用 verible-verilog-syntax 解析（识别 interface/class/package 与 module，避免误判 — fix M-04）
# 失败时退到正则 fallback
try:
    import subprocess, json
    out = subprocess.check_output(["verible-verilog-syntax", "--export_json", f]).decode()
    ast = json.loads(out)
    # 遍历 ast 找 ModuleDeclaration nodes
except Exception:
    # fallback: 正则 `^\s*module\s+(\w+)` + 排除 interface/class/package 关键字
    pass

# 然后建 dep 图：parent_module → set(child_module)
# Kahn 拓扑（child 先 parent 后）；检测环
# 写 file_list.f：incdir / define / 拓扑序文件
```

> verible 不可用时回退正则；两者都属开源工具，Cadence harness 不依赖 Genus/Xcelium 做此解析（综合/仿真工具读 `file_list.f`，不参与依赖排序）。

### Phase 2 — run_filelist_gen

`scripts/run_filelist.py`：`timeout 180 $BB_CAD_PYTHON <script_path> > <log> 2>&1`

### Phase 3 — parse_filelist

`scripts/parse_filelist.py`：

- 验证 `file_list.f` 存在
- 验证 `top_module` 对应文件是最后一个
- 计数 `module_count`
- log 含 `Cyclic dependency` → `error="cyclic: A->B->A"`

### Phase 4 — return

返回 JSON。`bba-guru-rtl` 直接把 `artifact_path` 传给下游 `bb-invoke-genus` / `bb-invoke-xcelium`。

## file_list.f 格式

`file_list.f` 是新模块功能目录划分的**权威声明**：每行携带 `<unit>/` 前缀，按功能单元分节
注释，整体仍按拓扑序（叶在前、top 在后）。路径相对于 `rtl/`（由 `bba-guru-rtl` 把 `rtl/`
作为 project_dir 传入）。示例：

```
+incdir+include
+define+TARGET_ASAP7

# (示例 only — 单元名由 bba-guru-rtl/bb-rtl-coder **按本设计 MAS 自行推导**；无固定单元清单)
# ---- TX path ----
tx/uart_tx.sv
tx/uart_tx_fsm.sv
# ---- RX path ----
rx/uart_rx.sv
# ---- register block ----
regs/uart_csr.sv
# ---- reused CBBs ----
cbb/bb_sync_fifo.sv
# ---- TOP (final line) ----
top/uart_top.sv
```

> 平铺到 `rtl/` 根的 `.sv`（如 `rtl/foo.sv`）属于**违规布局**，`bba-guru-rtl` 会把它们归到
> 合适的功能子文件夹再生成 file_list；本 skill 的递归扫描同时覆盖 `<unit>/*.sv` 与（遗留的）
> 根级 `*.sv`。

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| valid=true | 进 `bb-check-lint`（JasperGold checklint）|
| cyclic | 开 `arch-needs-fix`（模块循环必须重设计）|
| 找不到 top_module | `error="top not found"`，bba-guru-rtl 修正 |

## 资源索引

以下脚本/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 4-Phase 即可执行（脚本缺失时走 Bash + 内联 Python fallback）：

- `scripts/render_filelist_py.py`、`scripts/run_filelist.py`、`scripts/parse_filelist.py`
- `lib/sv_module_regex.py` — module/instantiation 正则集
- `Gotcha/sv_pitfalls.md` — interface/class 被误识别为 instantiation（verible 解析优先）
