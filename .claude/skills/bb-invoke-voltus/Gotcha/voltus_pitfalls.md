# Innovus Rail-Analysis Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-voltus` on the current Chiplet_Server toolchain.

## 1. Dynamic mode runs with zero switching activity

**Cause:** VCD/FSDB not loaded, activity file empty, or scope mapping failed. Dynamic IR can look
artificially clean.

**Fix:** `run_voltus.py` fast-fails `ACTIVITY_FILE_MISSING` before invoking the tool. If the file
exists but has no useful toggles, re-run `bb-invoke-xcelium` with a worst-case stimulus and check
the Innovus `read_activity_file` messages.

## 2. IR drop huge but timing passed

**Cause:** ASAP7 nominal VDD is only 0.7 V. Plain STA does not model rail drop, so timing can pass
while rail evidence shows weak PDN.

**Fix:** Widen/densify M8/M9 power straps, improve power pad/source placement, re-route, re-run
QRC and rail-analysis. The research-flow soft budget is 35 mV (<5% of 0.7 V); a miss warns but
does not by itself hard-fail if explicit evidence exists.

## 3. `restoreDesign` fails

**Cause:** `restoreDesign <cell> <view> <enc>` uses the wrong cell or view name.

**Fix:** The renderer defaults to `cell=top_module`, `view=route`. If the Innovus flow saved a
different view, fix the upstream save/restore convention rather than editing generated Tcl.

## 4. SPEF is missing or from the wrong corner

**Cause:** SPEF was extracted at a different corner or from an older routed database.

**Fix:** Run `bb-invoke-quantus` through Innovus `extractRC` after routing and pass the matching
corner SPEF. Do not run the direct install-tree `quantus` binary on Chiplet_Server.

## 5. EM/current-density evidence is unparsed

**Cause:** Current server exposes `report_power_rail_results`, not `report_em`. The parser can
only hard-pass EM if it finds an explicit violation count.

**Fix:** Treat `em_violations: null` as hard fail for final PD gate. Inspect
`rail_jpeak_<stamp>.rpt` / `rail_jrms_<stamp>.rpt`; add parser patterns only after seeing the
real report format.

## 6. `analyze_rail` syntax errors

**Cause:** Old standalone-Voltus-style Tcl was used.

**Fix:** On this host the verified signature is:

```tcl
set_rail_analysis_mode -method static -accuracy xd ...
analyze_rail core_power -type domain -output rail_<stamp>
```

Do not emit `analyze_rail -type static|dynamic -voltage ... -report_dir ...`.

## 7. `create_power_pads -auto` fails

**Cause:** `-auto` is not a valid option in the probed Innovus 25.12 help.

**Fix:** Use `create_power_pads -net {VDD} -auto_fetch`, guarded by `catch`.

## 8. License checkout fails

**Cause:** Required Cadence feature seat is unavailable.

**Fix:** Classified as `LICENSE_CHECKOUT_FAILED` and escalated. Do not print or commit license
endpoints; use site environment or private `BB_CAD_LIC_FILE`.

## 9. Power numbers differ from Genus post-synth estimate

**Cause:** Genus PLE estimates pre-route wire cap; rail-analysis uses the routed design and SPEF.

**Fix:** Report both numbers and the ratio. If the post-route number is extreme, check activity
mapping, clock gating, and SPEF freshness.

## 10. Standalone `voltus` is not found

**Cause:** The current server does not expose a standalone `voltus` binary.

**Fix:** This is expected. Keep using `bb-invoke-voltus` with `engine=innovus_rail_analysis` until
a standalone Voltus install is verified and `cadence_tool_versions.md` is updated.
