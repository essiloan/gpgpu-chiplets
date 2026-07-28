# Deployment State: cadence_harness at ~/Babel/.claude

Date: 2026-07-08  
Host: Chiplet_Server  
User: s8

## Current State

The Cadence-oriented `cadence_harness` runtime has been moved into the active Babel project root:

| Item | Path | Status |
|---|---|---|
| Active project root | `/home/s8/Babel` | active |
| Active Cadence harness runtime | `/home/s8/Babel/.claude` | active |
| Previous open-source harness backup | `/home/s8/Babel/.claude-opensourses` | preserved |
| Former standalone staging directory | `/home/s8/Babel/cadence_harness` | no longer runtime |
| Cadence harness docs | `/home/s8/Babel/doc/cadence_harness` and `.claude/references` | active docs |

## Runtime Root Resolution

`cadence_env.sh` derives the project root from its own installed location. In active deployment:

```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
```

Expected bindings:

```text
BB_CAD_PROJECT_ROOT=/home/s8/Babel
BB_CAD_CLAUDE_DIR=/home/s8/Babel/.claude
BB_CAD_ENV=/home/s8/Babel/.claude/scripts/cadence_env.sh
```

Skill runners under `.claude/skills/<skill>/scripts/*.py` use `Path(__file__).resolve().parents[4]`, which now resolves to `/home/s8/Babel`.


## Python Runtime

All harness Python invocations are pinned to Babel project's uv-managed virtual environment:

```text
BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python
```

Rules:

- Run scripts as `$BB_CAD_PYTHON <script.py> ...`.
- Hooks resolve Python through `cad_python()` in `.claude/hooks/lib/common.sh`.
- Executable Python scripts under `.claude/` use shebang `#!/home/s8/Babel/.venv/bin/python`.
- Do not use `python3`, system `python`, or `uv run python` in harness commands.

## Native Open-Source Validation Tools

Cadence remains the primary engine. If validation uses Icarus Verilog or Verilator, the harness must show the concrete `s8` user-native entry path:

| Tool | Required entry path | Resolved target | Version evidence |
|---|---|---|---|
| Icarus Verilog compile | `/home/s8/.local/bin/iverilog` | `/home/s8/.local/eda-tools/install/iverilog/13.0/bin/iverilog` | `Icarus Verilog version 13.0 (stable)` |
| Icarus Verilog runtime | `/home/s8/.local/bin/vvp` | `/home/s8/.local/eda-tools/install/iverilog/13.0/bin/vvp` | `Icarus Verilog runtime version 13.0 (stable)` |
| Verilator | `/home/s8/.local/bin/verilator` | `/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator` | `Verilator 5.050 2026-07-01 rev v5.050` |
| Verilator coverage | `/home/s8/.local/bin/verilator_coverage` | `/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator_coverage` | `Verilator 5.050 2026-07-01 rev v5.050` |

The symlink targets remain under `/home/s8/.local`, so they satisfy the user-native requirement.

## Canonical Audit Command

```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py   --root .   --mode deployed   --check-python   --check-commands   --check-surface-integrity   --check-pdk   --check-native-sim
```

A valid result confirms active runtime layout, ASAP7 binding, and native Icarus/Verilator binding.

## Validation Results (2026-07-08)

| Check | Result |
|---|---|
| `bash -n .claude/scripts/cadence_env.sh` | pass |
| JSON parse for settings/identity/manifest/schemas | pass |
| Python runtime audit | pass; `/home/s8/Babel/.venv/bin/python` |
| Python AST parse for `.claude/**/*.py` | pass |
| Active deployed audit with `--check-python --check-pdk --check-commands --check-native-sim` | pass |
| `_gate_common` regression tests | pass |
| Icarus smoke (`iverilog` + `vvp`) | pass; entry paths under `/home/s8/.local/bin` |
| Verilator lint smoke | pass; entry path `/home/s8/.local/bin/verilator` |
| Slash command coverage | pass; all public `bb-*` skills have command trampolines |
| Representative CLI help (`render_genus_tcl.py`, `render_innovus_tcl.py`, `render_xcelium_sh.py`, `validate_sdc.py`) | pass |


## Run Artifacts Boundary

Generated harness evidence belongs under `/home/s8/Babel/.claude/run_artifacts/`. The session-summary hook now defaults to `.claude/run_artifacts/session_summaries/` rather than creating extra `.claude/session_summaries` or `.claude/review` top-level directories. Source/config assets remain in agents, commands, hooks, references, schemas, scripts, and skills.

## Surface Integrity Validation

The active deployment now validates resource closure with `--check-surface-integrity`: agent names, command trampolines, hook file wiring, skill resource links, and Python shebangs. The latest full audit on 2026-07-08 returned `valid=true`, `warnings=[]`, and `disallowed=[]`.


## Project-Side Full-Flow Layout

The active Babel project now contains the Cadence design data-plane layout:

| Path | Role |
|---|---|
| `/home/s8/Babel/platforms/asap7` | ASAP7 project binding; records PDK paths/corners/MMMC template, no copied PDK collateral |
| `/home/s8/Babel/designs/README.md` | design directory contract |
| `/home/s8/Babel/designs/.template/cadence_full_flow_design` | reusable skeleton for new designs |
| `/home/s8/Babel/designs/<design>/runs/<run_tag>` | per-run EDA evidence bundle |

Directory maintenance command:

```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/maintain_project_layout.py --root . --apply
```

Full deployment audit includes `--check-project-layout`.
