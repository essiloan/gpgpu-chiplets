---
description: Run bba-guru-pd. Innovus floorplan/place/CTS/route/streamOut + QRC extractRC + integrated timing + rail-analysis + Conformal LEC + DRC → GDSII.
argument-hint: <design-path-or-issue-number>
---

Spawn the `bba-guru-pd` sub-agent (definition: `.claude/agents/bba-guru-pd.md`).

Expected `$ARGUMENTS`: a `designs/<name>` path, or an issue number carrying the `ready-for-pd`
label. The agent runs the full Cadence P&R flow in **Innovus**, post-route STA via **Innovus
integrated timing**, IR/power/current-density via **Innovus rail-analysis**, parasitics via
Innovus `extractRC`/QRC, DRC via Innovus `verify_drc`, LEC via **Conformal**, and exports GDSII,
then opens `signoff` for user review. Standalone Tempus/Voltus/Quantus/Pegasus remain documented
upgrade paths, not current Chiplet_Server execution engines.

Note: synthesis must have closed timing (WNS ≥ 0) before this can start.

On failure: report; do NOT auto-retry. Suggest `/bb-list-issues`.
