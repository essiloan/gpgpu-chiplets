---
description: Run bba-guru-synthesis. Drives the Stage-0 deterministic contract layer — SDC + CDC/RDC + Genus logic candidate (sealed, candidate-dir) + DFT audit + Conformal LEC (file-list) + Innovus setup/hold STA + scoped power, then deterministic fan-in → assemble_synth_report → exact-byte promotion to ready-for-pd.
argument-hint: <design-path-or-issue-number>
---

Spawn the `bba-guru-synthesis` stage owner (definition: `.claude/agents/bba-guru-synthesis.md`).

Expected `$ARGUMENTS`: a `designs/<name>` path, or an issue number carrying the `ready-for-synth`
label. The agent drives the **Stage-0 reshaped architecture**: it freezes a capability manifest,
authors the SDC (semantic coverage), runs **JasperGold CDC+RDC** (separate verdicts), synthesizes a
**Genus logic candidate** written to a run-local `--candidate-dir` (never the canonical netlist),
seals it via `synth_candidate.py`, derives an immutable release candidate, runs a **DFT readiness
audit** (profile-gated), proves equivalence with **Conformal LEC** (multi-file golden file-list),
closes **setup + hold** timing with Innovus integrated timing (separately parsed), produces
**scoped power** (vectorless/activity-driven; unknown stays null), then runs the deterministic
release: `synth_fanin.py` → `assemble_synth_report.py` → `promote_synth_candidate.py` (exact-byte
canonical promotion) → `bb-gate synth` → `ready-for-pd`.

Coverage precondition: verification must have closed `functional==100`, `line==100`,
`branch>=95`, `toggle>=90` before this can start (NOT "all four axes 100%" — branch/toggle have
explicit thresholds; an authorized waiver records the debt).

Retry policy: no opaque / same-input / unbounded retry. The agent performs **machine-bounded
design iteration** (≤6 candidates) on typed QoR/timing feedback; parser/setup/tool/license retries
use **separate counters** and never re-run EDA on identical inputs. Environment failure is not
"fixed" by editing RTL.

Note: Stage 1 (8 `bba-synth-*` nested workers) is not yet active; `bb-hook-synthesis-agent-allowlist`
stays dormant until those worker files exist. This command runs the new contracts as a single
foreground owner.
