---
name: bb-generate-tb
description: "根据 MAS + verification_plan + RTL 接口描述生成测试平台与 test cases 清单并预检。支持两种引擎：engine=xcelium（默认，SystemVerilog/UVM TB，xrun -lint 预检）与 engine=verilator（C++ TB，IMC-free 真覆盖率路径，slang advisory + 结构预检）。cocotb 已退役，不用于新验证。触发场景：(1) bba-guru-verification 在 plan 完成后；(2) 补充 corner case TB；(3) 显式 /bb-generate-tb。"
user-invocable: true

---

# bb-generate-tb

## 职责

读 MAS 接口表 + verification_plan FTP 列表 + rtl_artifact 模块清单，生成 TB 顶层 + base sequence + per-FTP sequence + covergroup（xcelium）或 **C++ testbench**（verilator），并跑 lint 预检。cocotb 不再是可选 TB 工具。

- 调用者：`bba-guru-verification`
- 上游：`bb-create-verif-plan`
- 下游：`bb-invoke-xcelium`（engine=xcelium）或 `bb-invoke-verilator`（engine=verilator）
- 禁止使用：Task / Agent / Skill

## Engine 选择（`engine=xcelium|verilator`）

决定 TB **语言**（在生成前选定，因 TB 语言依赖引擎）：

| 维度 | engine=xcelium（默认） | engine=verilator |
|------|------------------------|------------------|
| TB 语言 | `tb/*.sv`（SystemVerilog/UVM） | `tb/tb_<top>.cpp`（C++ harness） |
| 端口对齐 | `_collect_ports` → SV signal 声明 + DUT 连接 | `_collect_ports` → `dut-><port>` 驱动（clk/rst + 全部 input） |
| Phase-3 lint | `xrun -lint -sv`（xmvlog 全量 SV 语法） | **C++ 结构检查**（gate）+ `slang --lint-only` advisory（license-free，预测可综合性） |
| 下游 simulator | `bb-invoke-xcelium` | `bb-invoke-verilator`（OSS，license-free） |
| 覆盖率来源 | IMC（`cov_work/`） | `verilator_coverage`（`coverage.dat`） |

> engine=verilator 是 **IMC-free 真覆盖率路径**：生成的 C++ TB 编译进 Verilator 仿真器，产出**真实测量**的 line/branch/toggle。生成器产出的是**可编译的骨架**（stimulus + functional accounting 标 TODO，由 agent 专门化），与 SV 的 smoke skeleton 同理。C++ TB 的 stdout 契约对齐 `bb-invoke-verilator/parse_verilator.py`：`printf("Coverage: NN %%")`（functional）+ 不打 `TEST PASS/FAIL`（未专门化前 status=skip）。详见 `bb-invoke-verilator/assets/tb_template.cpp`。

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| mas_path | path | true | — | `designs/<name>/mas/mas.json` |
| verif_plan | path | true | — | `designs/<name>/verif/verification_plan.md` |
| rtl_artifact | path | true | — | `designs/<name>/rtl_artifact.json`（设计根；非 `rtl/` 子目录）|
| design_name | string | true | — | — |
| engine | enum | false | `xcelium` | `xcelium` \| `verilator`。选 TB 语言 |
| tb_style | enum | false | `uvm` | `uvm` only. `cocotb` is rejected by policy; verilator always emits C++. |
| file_list | path | false | `designs/<name>/file_list.f` | RTL flist（xrun lint 用；cpp 模式供 slang advisory） |
| stamp | string | false | `<auto>` | — |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | `designs/<name>/tb/` (目录) |
| `engine` | `xcelium` \| `verilator` |
| `tb_language` | `sv` \| `cpp` |
| `tb_top` | `designs/<name>/tb/tb_top.sv`（sv）或 `designs/<name>/tb/tb_<top>.cpp`（cpp） |
| `tb_files` | list[path] |
| `test_cases` | int |
| `lint_clean` | bool（sv: xrun -lint 通过无 `xmvlog: *E`；cpp: C++ 结构检查无 HIGH） |
| `valid` | bool |
| `error` | string\|null |
| cpp-only | `slang_ran` / `slang_errors` / `slang_warnings`（advisory，非 gate） |

## 产物结构

engine=xcelium：
```
designs/<name>/
├── tb/
│   ├── tb_top.sv
│   ├── seq_base.sv
│   ├── seq_<FTP-id>.sv  (每 FTP 一个)
│   └── coverage.sv      (covergroups 与 plan 对齐)
└── verif/
    └── test_cases.md    (FTP → seq 映射)
```

engine=verilator：
```
designs/<name>/
├── tb/
│   └── tb_<top>.cpp     (C++ harness：V<top>.h + tick + 端口驱动 + Coverage/SMOKE printf + VerilatedCov::write)
└── verif/
    └── test_cases.md
```

## 4-Phase 执行

### Phase 1 — render_tb_py

`scripts/render_tb_py.py` 把 `engine`（校验 ∈ {xcelium, verilator}）连同 top/clock/interfaces 写进 config：

```python
import json
params = json.load(open(params_path))      # engine, top_module, interfaces, tb_style, ...
config  = render_tb_py.render(params)      # engine 透传；verilator 时 tb_style 被忽略
```

### Phase 2 — run_gen_tb（按 engine 分发）

`timeout 300 $BB_CAD_PYTHON scripts/run_gen_tb.py <config.json> <out_dir> > <log> 2>&1`

- **xcelium** → `_gen_sv_tb`：MAS 接口 → SV signal 声明 + DUT 端口连接 + smoke initial（与开源版一致；UVM 是 IEEE 1800.2，Xcelium 原生支持）。
- **verilator** → `_gen_cpp_tb`：端口 → `dut-><port>`。生成 `tick()` lambda（绑定真实 clk 端口）、复位、input 端口 smoke sweep（按 width 掩码）、`printf("Coverage: 0.0 %%")` 占位 + `printf("SMOKE RUN...")`、`dut->final(); VerilatedCov::write("coverage.dat");`。stimulus/functional 标 TODO。

### Phase 3 — lint_check（按 tb-type 分发）

`scripts/parse_tb_lint.py --tb-type {sv|cpp} --top-module <top> ...`

- **sv**（engine=xcelium）：`xrun -lint -sv -64 -xmlibdir <cache> -f <flist> <tb_top>`。解析 `xmvlog: *E/W` → errors/warnings；`lint_clean` = rc==0 且无 `*E`。
- **cpp**（engine=verilator）：C++ **结构检查**为 gate（`#include "V<top>.h"` / `verilated.h` / `verilated_cov.h` / `VerilatedCov::write(` / `dut->final()` / `printf("Coverage:` 任缺 → HIGH，blocks `lint_clean`）；**slang advisory** 在 flist 存在时跑一次 `slang --lint-only`（license-free，ms），解析 `error:`/`warning:` 落 `slang_*` 字段——**advisory 非阻塞**，因为 C++ 真正编译在 `bb-invoke-verilator`（`VERILATOR_BUILD_FAILED` 在那里抓）。

### Phase 4 — return

返回 JSON。`bba-guru-verification` 据此触发对应 simulator。

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| valid=true, lint_clean=true | 进 `bb-invoke-xcelium`（sv）或 `bb-invoke-verilator`（cpp）跑 sim |
| lint_clean=false | 重生成 1 次 |
| 重生成仍失败 | `error="TB lint persistent"`；人工介入 |
| sv: xrun license 失败 | `error=XRUN_LICENSE_FAILED` → escalate-user |
| cpp: slang advisory 报 RTL error | 记录 `slang_errors`（advisory）；仍可进 `bb-invoke-verilator`，若 build 失败由其 `VERILATOR_BUILD_FAILED` 捕获 |

## 资源索引

- `scripts/render_tb_py.py`（engine 透传）、`scripts/run_gen_tb.py`（sv/cpp 分发）、`scripts/parse_tb_lint.py`（sv xrun / cpp 结构+slang）
- `assets/tb_top.sv.tmpl`、`assets/seq.sv.tmpl`、`assets/coverage.sv.tmpl`（sv；UVM 是 IEEE 1800.2）
- `assets/tb_top.cpp.tmpl`（cpp 参考模板；生成器对齐 `bb-invoke-verilator/assets/tb_template.cpp` 的契约）
- `references/uvm_quickref.md`、`references/xrun_lint_format.md`
- `Gotcha/sv_uvm_pitfalls.md`、`Gotcha/xrun_tb_pitfalls.md`

**项目级 Coding Style 参考**：
- `wiki/codingstyle/systemverilog/systemverilog-style-guide.md` — SystemVerilog Style Guide (systemverilog.io)
- `wiki/codingstyle/verilog/freescale-verilog-hdl-coding-standard.md` — Freescale Verilog HDL Coding Standard SRS V3.2
