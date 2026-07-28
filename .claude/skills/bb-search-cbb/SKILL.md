---
name: bb-search-cbb
description: "在 wiki/cbb/ 搜索可复用 Common Building Block（sync-fifo / 2ff-sync / clock-gate 等），返回匹配模板路径。bba-architect 在 MAS 中识别复用组件时调用。触发场景：(1) bba-architect 拆分子模块识别 CBB；(2) 显式 /bb-search-cbb。"
user-invocable: true
---

# bb-search-cbb

## 职责

按 pattern 搜索 `wiki/cbb/` 目录，输出可复用 CBB 列表。调用方据匹配进一步调 `bb-get-interface-template` 获取接口表。

**Tool-agnostic** — 与开源 Babel harness 完全共享同一规格。CBB（Common Building Block）是工艺/工具无关的复用单元（如 2ff 同步器、sync-FIFO、clock-gate），Cadence 流程（Genus 综合、JasperGold CDC 检查）与 OSS 流程消费的是同一份 wiki 描述；本 skill 只读 markdown，不调用 EDA 工具。

- 调用者：`bba-architect`
- 关联：`bb-get-interface-template`（获取详细接口）
- 禁止使用：Task / Agent / Skill

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| pattern | string | true | — | CBB 关键词（`sync-fifo` / `2ff` / `clock-gate`）|
| max_results | int | false | `10` | 最多返回条数 |

## Output Contract

| field | 值 |
|-------|----|
| `artifact_path` | — |
| `status` | `found` / `not_found` / `search_error` |
| `matches` | `[{name:str, path:str, score:int}]`（name = basename 去 `.md`；score 越高越相关）|
| `total` | int（截断前全部命中数）|
| `errors` | `[str]`（如缺失 search-path 提示）|

## 4-Phase 执行

### Phase 1+2 — run_search

```bash
$BB_CAD_PYTHON scripts/run_search.py --pattern "<pattern>" --max-results <N> \
    --project-dir . --out <out.json>
```

`run_search.py` 接受 `--pattern`（与本文档一致）或 legacy positional `<query.json> <project_dir>`。底层对 `wiki/cbb/` 全量扫描 markdown，按 keyword 命中数打分（**无 embedding/索引**；见 `doc/cadence_harness/knowledge_architecture_audit.md`）。脚本缺失时 agent 可直接 `Grep` over `wiki/cbb/` 兜底。

### Phase 3 — parse_cbb_list

`scripts/parse_cbb_list.py`：

- 每行一条文件路径 → 提取 basename 去 `.md` 作为 `cbb_name`
- 排序去重

### Phase 4 — return

返回 JSON。`bba-architect` 据 `cbb_name` 调 `bb-get-interface-template` 取接口表，填入 MAS `modules[].interface`。

## 收敛 / 失败

| 状态 | 行动 |
|------|------|
| count>0 | 调用方进入接口模板提取（`bb-get-interface-template`）|
| count==0 | 该子模块在 MAS 中标 `reuse: none`，需从头实现 |

> Cadence 流程提示：`2ff-sync` CBB 命中后，`bb-check-cdc`（JasperGold CDC）会验证跨域信号确实被该同步器保护 — 因此 MAS 中正确标注 CBB 复用直接降低 CDC 违例。

## MVP CBB 覆盖

```
wiki/cbb/
├── sync-fifo.md
├── 2ff-sync.md
├── clock-gate.md
└── ventus_gpgpu.md
```

## 资源索引

以下脚本/参考文件与开源 Babel harness 共享；本 SKILL.md 自包含，agent 据上述 4-Phase 即可执行（脚本缺失时直接用 Bash `rg -l` 内联执行）：

- `scripts/render_search.py`、`scripts/run_search.py`、`scripts/parse_cbb_list.py`
- `references/cbb_catalog.md` — CBB 一览（含参数/适用场景）
