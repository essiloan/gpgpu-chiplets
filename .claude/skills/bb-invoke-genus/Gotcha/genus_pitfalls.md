# Genus Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-genus` and their fixes.

## 1. `not a recognized attribute` on `set_attribute` / `set_target_library`

**Cause:** Genus 25.12 deprecated the legacy RTL-Compiler API.
**Fix:** Use the modern `set_db` / `read_lib` / `read_hdl` flow (see `genus_tcl_template.md`).
This is why the open-source yosys port's `set_db target_library_file` attempts all failed on
this box — 25.12 wants the MMMC-style `read_lib` only.

## 2. `Checking out license: Genus_Synthesis` then hang / abort

**Cause:** No license seat (`CDS_LIC_FILE` wrong or all seats in use).
**Fix:** Check the site/private license source out of band; do not commit the endpoint. If
available, `lmstat -a -c "$CDS_LIC_FILE"` can confirm feature availability.
The skill classifies this as `LICENSE_CHECKOUT_FAILED` → `escalate-user` (not auto-fixable).

## 3. `cannot find library` / empty cell list

**Cause:** ASAP7 `.lib.7z` not extracted (Genus can't read `.7z`).
**Fix:** `7z x $SC7P5T_28/LIB/NLDM/*TT_nldm_*.7z -oliberty/` (see `asap7_libs.md`).

## 4. Netlist routes poorly in Innovus (congestion / DRC storm)

**Cause:** PLE not enabled. Without PLE, Genus estimates wireload abstractly and Innovus disagrees.
**Fix:** ALWAYS `set_attr -module <top> enable_ple true` (ASAP7 hard requirement). The renderer
enables it by default; only disable for a quick syntax-check pass.

## 5. `elaborate` fails with `unresolved module`

**Cause:** A submodule not in `file_list.f`, or wrong read order.
**Fix:** Re-run `bb-find-module-deps` (topological order, leaves first). Genus `read_hdl` does
not need strict order (it elaborates after reading all), but a missing file still fails.

## 6. Timeout on large design

**Cause:** Single-flat synth of a big hierarchy.
**Fix:** Switch to `mode=hierarchical` (synth sub-blocks, then top) using Genus-native
hierarchical synthesis. Increase `BB_CAD_TIMEOUT_BB_INVOKE_GENUS`.

## 7. Headless: `No DISPLAY environment variable set`

**Cause:** Genus tries GUI by default.
**Fix:** Always invoke `genus -no_gui -files <tcl>`. The runner passes `-no_gui`.

## 8. SDC silently ignored

**Cause:** SDC read before clocks/ports exist (i.e. before `elaborate`).
**Fix:** Order is `read_hdl → elaborate → read_sdc`. The renderer enforces this order.
