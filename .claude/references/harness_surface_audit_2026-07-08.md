# cadence_harness Surface Audit — 2026-07-08

Status: completed  
Host: Chiplet_Server  
Project root: `/home/s8/Babel`  
Runtime root: `/home/s8/Babel/.claude`

## Scope

Directory-level audit and refinement of the active Cadence Claude Code harness surfaces:

- `agents/`
- `commands/`
- `hooks/`
- `references/`
- `run_artifacts/`
- `schemas/`
- `scripts/`
- `skills/`
- root files: `CLAUDE.md`, `settings.json`, `identity.json`, `cadence-harness.json`

## Key Fixes

| Surface | Fix | Reason |
|---|---|---|
| `skills/` | Restored tool-agnostic templates/scripts/references from `.claude-opensourses` into the active Cadence skill directories, excluding old open-source invoke skills and pycache. | `SKILL.md` referenced required resources that were absent after the Cadence migration. |
| `scripts/audit_harness_layout.py` | Added `--check-surface-integrity`. | Layout-only audit could not catch command/skill/hook/resource closure failures. |
| `hooks/bb-hook-change-propagate.sh` | Replaced quoted downstream string parsing with explicit `STAGE`/`DOWNSTREAMS` assignment. | Previous shell splitting could create stale marker names with embedded quotes. |
| `hooks/bb-hook-session-summarize.sh` | Moved default summaries to `.claude/run_artifacts/session_summaries/`. | Generated session summaries are run artifacts, not new top-level harness source directories. |
| `hooks/bb-hook-validate-input-schema.sh` | Added slash-argument design-name parsing and removed temp-file error handling. | Supports `/bba-guru-* <design>` prompts and avoids unnecessary temp cleanup. |
| `scripts/cadence_env.sh` | Prepends `/home/s8/.local/bin`, fail-closes native sim fallback when required, exports `PYTHONDONTWRITEBYTECODE=1` and `PYTHONNOUSERSITE=1`. | Enforces user-native Icarus/Verilator and Babel `.venv` Python hygiene. |

## Audit Result

Canonical command:

```bash
cd /home/s8/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/audit_harness_layout.py \
  --root . \
  --mode deployed \
  --check-python \
  --check-commands \
  --check-surface-integrity \
  --check-pdk \
  --check-native-sim
```

Result on 2026-07-08:

```text
valid=true
disallowed=[]
warnings=[]
agents=5
commands=35
skills=30
skill_resource_refs=116
hooks_registered=7
python_files=77
```

## Additional Smoke Checks

| Check | Result |
|---|---|
| Bash syntax for `cadence_env.sh` and all hooks | passed |
| AST parse for all `.claude/**/*.py` using `/home/s8/Babel/.venv/bin/python` | passed |
| JSON parse for `.claude/**/*.json` | passed |
| `_gate_common` regression tests | passed |
| Restored search/review/template helper script smoke | passed |
| Hook smoke for change propagation and session summary in temp workspace | passed |
| `cadence_env` probe | printed native `/home/s8/.local/bin/{iverilog,vvp,verilator,verilator_coverage}` and current Cadence tool paths; no license endpoints recorded |

## Caveats

- Existing Python `__pycache__` files are counted by the surface audit as generated cache inventory but are not source/config assets. New bytecode generation is disabled for harness runs.
- No full RTL-to-GDS Cadence run was performed in this audit; validation is architecture, configuration, script, hook, resource-closure, PDK-binding, and smoke level.
