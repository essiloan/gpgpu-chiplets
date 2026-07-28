# Quantus Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-quantus` and their fixes.

## 1. qrcTechFile corner mismatch → silent timing corruption

**Cause:** SS corner analysis but `qrcTechFile_typ03_scaled4xV06` bound (or vice versa). Extraction
completes fine; numbers are just wrong, and Tempus sign-off looks better than reality.
**Fix:** The renderer takes `--qrc-tech-file` and `--corner` as a pair; ALWAYS cross-check using
the table in `references/qrc_setup.md`. This is the #1 source of phantom timing passes.

## 2. Standalone SPEF disagrees with Innovus-internal extractRC

**Cause:** One of: (a) Innovus in-flow extraction didn't bind a qrcTechFile (used default), (b)
different effort level between the two, (c) design changed between Innovus save and this run.
**Fix:** Re-save the Innovus `.enc` immediately before running this skill. Force the in-flow
extraction to use the same qrcTechFile + effort. Acceptable divergence < 5% on total cap.

## 3. SPEF is < 1 KB → extraction ran but produced nothing

**Cause:** DEF/netlist not loaded (restoreDesign failed silently), or no routed nets in the
design.
**Fix:** Check the log for `restoreDesign` errors. `parse_quantus.py` flags this as
"extraction produced empty SPEF". Re-run Innovus routing, re-save, retry.

## 4. `set_qrc_tech_file` rejected

**Cause:** Path wrong, or the file is one of ASAP7's `_7m2XaYd_...` variants that needs a layer
match.
**Fix:** Confirm the file exists (`ls $SC7P5T_28/qrc/`). Use the exact filename; don't rely on
glob expansion in the TCL if the path has special chars. The skill refuses to run if the file
isn't found (`QRC_TECH_FILE_MISSING`).

## 5. Effort=high is 10× slower with <1% cap change

**Cause:** Coupled-RC (CCS) extraction at high effort barely differs from medium on ASAP7's
predictive stack.
**Fix:** Use `medium` for everything except the final sign-off corner, where `high` is worth it
only if Tempus reports marginal (< 0.1 ns) slack.

## 6. License checkout fails

**Cause:** Innovus seat busy.
**Fix:** `lmstat -a -c $CDS_LIC_FILE`. `LICENSE_CHECKOUT_FAILED` → `escalate-user`.

## 7. `write_spef` path unwritable / wrong corner suffix

**Cause:** Out dir not created, or filename collision across corners.
**Fix:** The renderer writes `<top>_<corner>.spef` so multi-corner SPEFs coexist. Ensure the
out dir is created first (`Path.mkdir(parents=True)` — the renderer does this).

## 8. `extractRC` runs forever on a huge flat design

**Cause:** Flat extraction of a multi-million-instance design.
**Fix:** Hierarchical extraction (extract blocks, then top), or lower effort. Raise
`BB_CAD_TIMEOUT_BB_INVOKE_QUANTUS`.

## 9. read_def path (no .enc) — LEF/DEF mismatch

**Cause:** DEF version doesn't match the LEF, or section ordering wrong.
**Fix:** Prefer the `.enc` input path (restoreDesign handles bookkeeping). Only fall back to
`--def-path` + `--lef-glob` when no `.enc` exists. Pass tech LEF first in the glob.

## 10. Innovus reports "Quantus: command not found"

**Cause:** Innovus install on this box missing the Quantus share bundle, or wrong Innovus on PATH.
**Fix:** Confirm `innovus -version` shows 25.12. If genuinely absent, escalate to user
(see MEMORY.md babel-toolchain-setup).
