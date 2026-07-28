## Overview
Cadence-variant of the Babel AI-native Chiplet design flow — the same 5-agent pipeline, the same
spec→RTL→verif→synth→PD→GDSII shape, but the EDA engines are **Cadence** (Genus / Xcelium /
Innovus / Conformal / JasperGold, with Innovus integrated timing/QRC/rail-analysis) on **ASAP7 7nm**. It is now actively deployed as the project-local runtime at `/home/s8/Babel/.claude`.

## Quick Start
```
1. cd ~/Babel && claude                    # active deployment: project root is Babel
2. source .claude/scripts/cadence_env.sh   # wire Cadence tools + ASAP7; license comes from site/private env
3. Place idea at: designs/<name>/idea/*.md
4. /bba-architect <name>      # PRD -> ARCH -> MAS
5. /bba-guru-rtl             # MAS -> RTL (JasperGold/xrun lint)
6. /bba-guru-verification    # RTL -> test_report.json (Xcelium cov_work; IMC currently not found)
7. /bba-guru-synthesis       # -> synth_report.json (Genus + Conformal + Innovus timing)
8. /bba-guru-pd              # -> GDSII (Innovus + QRC + rail-analysis + DRC + LEC)
```
Pipeline: `idea → PRD → ARCH → MAS → RTL → VERIF → SYNTH → PD → GDSII`

## Directory
```
.claude/agents/    5 bba-* orchestrators (architect/rtl/verification/synthesis/pd)
.claude/commands/  35 slash-command trampolines (/bba-*, /bb-*)
.claude/skills/    30 public bb-* skills + _gate_common; each skill owns scripts/templates/references/assets where needed
.claude/hooks/     enforcement hooks (validate-bash, commit-gate, change-propagate, …) + lib/common.sh
.claude/schemas/   inter-stage JSON schemas (idea/mas/rtl_artifact/test_report/synth_report/pd_report/fix_iter)
.claude/references/  cadence_tool_versions, asap7_cadence_corners, asap7_cadence_assets, conventions, flow, surface audits
.claude/run_artifacts/ generated smoke logs, session summaries, and rebuildable knowledge caches; not source/config assets
.claude/scripts/   cadence_env.sh, audit_harness_layout.py, adaptive/adaptive_init.py, knowledge/*.py
doc/cadence_harness/   human-facing Cadence harness docs
platforms/asap7/       project-side ASAP7 binding; no copied PDK collateral
designs/<design>/      project-side design data plane and EDA evidence
```

Boundary rule: every runtime/configuration/reference asset for the active Cadence harness belongs under `/home/s8/Babel/.claude`. Human-facing Cadence docs belong under `/home/s8/Babel/doc/cadence_harness/`. The previous open-source harness is preserved at `/home/s8/Babel/.claude-opensourses`.

## Agents vs Skills
- **Agents** (`.claude/agents/bba-*.md`): top-level orchestrators invoked via `/bba-architect`, `/bba-guru-rtl`, …
- **Skills** (`.claude/skills/bb-*/SKILL.md`): single-purpose tools (`bb-invoke-genus`, `bb-invoke-innovus`, `bb-check-lint`, `bb-create-sdc`, `bb-gate`, …).
- **Commands** (`.claude/commands/*.md`): thin trampolines that spawn agents.

## Local Learning Mode
The harness uses a local-only learning surface: `wiki/**` for reusable engineering knowledge, `.claude/references/knowledge_*.md` and `source_registry.yaml` for source governance, `.claude/scripts/knowledge/*.py` for deterministic catalog/search/PDF-cache maintenance, and `.claude/run_artifacts/knowledge_*` for rebuildable generated caches. Use `/bb-search-knowledge` for unified local search. Do not add WebSearch/MCP/external retrieval to the core flow. The loop is closed by `/bb-capture-lesson`, which writes distilled stage lessons into `wiki/lessons/` (enforced by the `lesson_captured` gate check on rtl/test/synth/pd and the `bb-hook-handoff-lesson-check` handoff hook on all 5 stages) so the wiki grows from every run.

## EDA Toolchain (canonical versions: `.claude/references/cadence_tool_versions.md`)

| Tool | Version (live) | Function |
|------|----------------|----------|
| Genus | 25.12-s067_1 | RTL synthesis (PLE, multi-V_T) |
| Xcelium (xrun) | 26.03-a081 | Functional sim + coverage |
| Innovus | 25.12-s079_1 | P&R (floorplan/place/CTS/route/extract/streamOut) — replaces Magic+QRouter+KLayout |
| JasperGold | 2026.03 | Formal (CDC/RDC, SVA proof, lint) |
| Conformal LEC (`lec`) | 25.20-s200 | LEC equivalence |
| Innovus integrated timing | 25.12 | STA/MMMC; standalone Tempus not on this box |
| Innovus rail-analysis | 25.12 | IR/power/current-density evidence; standalone Voltus not on this box |
| Quantus QRC via Innovus | IQuantus/TQuantus 24.1.0-s365 | QRC parasitic extraction via `extractRC`; direct `quantus` not on PATH |
| Joules wrapper | xrun 26.03 backend | Joules-on-Xcelium wrapper, not a standalone Voltus substitute |

Env: `source .claude/scripts/cadence_env.sh` (override: `BB_CAD_ENV`).

Python runtime: all harness Python invocations must go through `BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python`, the Babel project uv-managed `.venv` executable. Do not call `python3`, system `python`, or `uv run python` from harness scripts/hooks/docs.

Native open-source validation tools: if a smoke/fallback validation uses Icarus Verilog or Verilator, the harness pins and prints the `s8` user-native binaries under `/home/s8/.local/bin` (`iverilog`, `vvp`, `verilator`, `verilator_coverage`).

**IMC-free coverage path**: Verilator 5.050 + `verilator_coverage` (OSS, license-free) is wired into `bb-invoke-verilator` (`/bb-invoke-verilator <file_list> <tb_cpp> <top>`) as the working alternative to xcelium+IMC — it produces REAL measured line/branch/toggle/expr/fsm coverage into a `test_report.json` with no IMC installed. Prefer it when IMC is absent or for license-free CI; xcelium+IMC remains the primary path when available. (UCIS/pyucis was probed and is NOT viable — see `doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md`.)

Native open-source & quality tools (installed on this box, license-free — several skills use these directly):
- **slang 11.0.0** — compiler-grade SystemVerilog lint (`--lint-only`, ms, no license, no top needed). `bb-check-lint engine=slang` = authoritative license-free gate; `engine=auto` = slang advisory pre-pass before JasperGold/xrun. First SV-quality check to try when you need a fast, license-free lint.
- **ripgrep (rg) 15.1** — fast keyword search; primary engine for `bb-search-cbb` / `bb-search-protocol` (falls back to Python `rglob` if `rg` absent).
- **ruff 0.15 (rule set `F,E9`) + shellcheck 0.11 (`-x`)** — harness self-lint via `$BB_CAD_PYTHON .claude/scripts/lint_harness.py` (modes: report / `--fix` / `--check` gate / `--json`).
- Also available: `fd`, `jq`, `bat`, `delta`, `yq`, `shfmt`, `pyright`, `black`, `mypy`, `pre-commit`. (Detail + swap record: `doc/cadence_harness/tool_upgrade_record_2026-07-08.md`.)

Surface integrity audit: run `$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py --root . --mode deployed --check-surface-integrity` to validate agents, commands, hooks, skill resource links, and Python shebangs. Full audit adds `--check-python --check-commands --check-project-layout --check-pdk --check-native-sim`.

Project-side design directory contract: `platforms/asap7/` binds the server PDK, while each `designs/<design>/` contains stable stage directories plus `runs/<run_tag>/{manifest.json,scripts,log,report,data,work}`. Maintain it with `$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --apply`.

> ⚠️ Not installed standalone on this box: Tempus, Voltus, Pegasus, Assura, Calibre, and Quantus on
> PATH. The flow uses Innovus integrated timing, Innovus QRC/rail-analysis,
> Innovus `verify_drc`/`verifyConnectivity`
> (in-design DRC/connectivity), and Conformal LEC (logical equivalence, not physical LVS).
> Each relevant skill carries an `--engine`/`--deck` switch so a license slots in without code change.

## ASAP7
7nm predictive PDK at `$ASAP7_ROOT` (= `~/PDK/asap7`). Standard cell lib: `asap7sc7p5t_28`.
LEF / NLDM Liberty (multi-V_T) / qrcTechFile / GDS — all consumed by Cadence; see
`.claude/references/asap7_cadence_assets.md`. MMMC corners: `.claude/references/asap7_cadence_corners.md`.

## Open-source → Cadence mapping (one line)
yosys→Genus · verible→JasperGold checklint · verilator→Xcelium · verilator_coverage→Xcelium cov_work (IMC currently not found) ·
pyverilog-CDC→JasperGold CDC · OpenSTA→Innovus integrated timing (Tempus upgrade path) ·
(none)→Conformal LEC · (none)→JasperGold formal · Magic+QRouter+KLayout→Innovus ·
Magic-extract→Quantus via Innovus `extractRC` · (none)→Innovus rail-analysis (Voltus upgrade path) ·
Magic/KLayout-DRC→Innovus verify_drc · Netgen-LVS→Conformal LEC + verifyConnectivity surrogate (not foundry physical LVS).
