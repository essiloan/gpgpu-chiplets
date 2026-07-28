# Tempus / Innovus-STA Pitfalls — cadence_harness

Known failure modes of `bb-invoke-tempus` and their fixes.

## 1. `ENGINE_NOT_FOUND` on engine=tempus — the current-box reality

**Cause:** There is **no standalone `tempus` binary** on this box (see
`references/cadence_tool_versions.md` ⚠️ section). `run_tempus.py` reports `ENGINE_NOT_FOUND`.
**Fix:** Re-run with `engine=innovus` (default). Innovus integrated timing
(`extractRC` + `timeDesign` + `report_timing` + MMMC) is sign-off-grade and is the supported
path here. Standalone Tempus remains the documented commercial upgrade; when a license lands,
flip `--engine tempus` and no other code changes (the TCL contract is identical).

## 2. post_pd mode without SPEF — silent accuracy loss

**Cause:** `extractRC` inside Innovus uses the QRC techfile to estimate parasitics, which is
good but not identical to standalone Quantus sign-off SPEF.
**Fix:** For true sign-off, generate SPEF via Quantus (`bb-invoke-innovus` extractRC →
`write_spef`) and pass `--spef-path`. Without it the run still produces a number, just less
authoritative; the parser does NOT fail, but the caller should treat post_pd-no-SPEF as
provisional.

## 3. Corner separator convention — parser keys on `=== CORNER <name> ===`

**Cause:** `parse_sta.py` segments the log on the exact marker `=== CORNER <name> ===`. Both
engines emit this via `puts`; do **not** hand-edit the rendered TCL to change the marker text
or spacing. Corner names must match the canonical spelling (`ss_0p72v_100c`, lowercase,
underscore-only, `0p72` not `0.72` — see `asap7_cadence_corners.md`).
**Fix:** If you add a custom corner, emit the marker with the same `puts "=== CORNER <c> ==="`
form; otherwise the parser falls back to a single-corner best-effort parse.

## 4. `report_timing -view <name>` fails with "view not found" (innovus engine)

**Cause:** The view name in the saved `.enc` is not always identical to the corner name — it
depends on how `bb-invoke-innovus` named the analysis views at `init_design`.
**Fix:** Default MMMC setup names views after corners, so `-view ss_0p72v_100c` works. If the
view naming was customized, open the `.enc` and check `all_setup_views` / `all_hold_views`,
then adjust the rendered TCL (or re-run `bb-invoke-innovus` with canonical naming). The
`timeDesign` summary always prints per-view WNS regardless, so the parser still recovers a
number from the table.

## 5. Hold violations at `ff_0p88v_m40c` after route

**Cause:** Hold fails the fast/cold corner — typical post-route; needs delay buffers.
**Fix:** `bba-guru-pd` runs `opt_design -hold` / `addHoldBuffer` and re-routes. If still
violating, open `synth-needs-fix` — may need tighter SDC uncertainty or a redesign of the
capturing flop. Do NOT just widen the hold margin silently.

## 6. `extractRC` hangs or runs very long

**Cause:** Huge design + coarse QRC setting; or extraction over the full metal stack when only
signal layers are needed.
**Fix:** Set `setExtractRCType -rcCorner <name>` to bound extraction; restrict layers via
`setAnalysisMode -analysisType onChipVariation`. Increase `BB_CAD_TIMEOUT_BB_INVOKE_TEMPUS`
(quoted as `TEMPUS_TIMEOUT`). Prefer standalone Quantus SPEF + read_spef over re-extracting in
the STA run.

## 7. `read_spef` mismatch on instance hierarchy

**Cause:** SPEF was extracted against a different hierarchy name (e.g. `tb_top/dut` vs `dut`).
**Fix:** Re-extract SPEF against the design's own hierarchy (`<top_module>`), or use
`read_spef -instance <path>`. Innovus's own `extractRC` avoids this entirely.

## 8. `TIMING_PARSE_FAILED` — slack line not recognized

**Cause:** Innovus/Tempus version phrasing drift; the report uses a slack format none of the
fallback regexes match.
**Fix:** The parser tries `WNS`, `worst slack`, `= Slack`, `tns`. Inspect
`timing_reports/setup_<corner>.rpt`; if the phrasing differs, extend `extract_corner_metrics`
in `parse_sta.py`. **Never** treat an unparseable corner as `timing_met=true` — the parser
fails closed (`valid=false`) for safety.

## 9. VERSION_MISMATCH (innovus engine)

**Cause:** `cadence_env.sh` puts a non-25.12 Innovus on PATH.
**Fix:** `innovus -version` must show `25.12`. Fix `BB_CAD_ENV` (default
`.claude/scripts/cadence_env.sh`).

## 10. Innovus GUI launch in headless run

**Cause:** Innovus tries to open the GUI.
**Fix:** The runner always passes `-no_gui`. Do not strip it for "debugging" in a regression —
use `innovus -files <tcl>` interactively in a separate shell with DISPLAY set instead.
