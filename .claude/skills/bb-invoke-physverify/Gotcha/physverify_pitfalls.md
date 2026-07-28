# Physical Verification Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-physverify` and their fixes.

## 1. `--deck pegasus|calibre` → `DECK_BINARY_NOT_INSTALLED`

**Cause:** This box has NO standalone Pegasus / Assura / Calibre. The binary probe fails.
**Fix:** Re-run with `--deck innovus` (default) to use Innovus's built-in verify_drc /
verifyConnectivity / verifyGeometry. For a real GDS-level sign-off, escalate to user to install
Pegasus/Calibre (see `references/asap7_verify_decks.md`). This is by design, not a bug.

## 2. Innovus `verify_drc` clean but tape-out would fail

**Cause:** `verify_drc` only checks Innovus's routing against ASAP7 LEF/via abstracts. It does
NOT run the foundry's full GDS rule deck (spacing-to-fill, density, dummy-metal, etc.).
**Fix:** Accept Innovus DRC as the **in-flow** gate. Document that GDS-level sign-off needs
Pegasus/Calibre. The skill's `clean=true` means "Innovus routing is legal", NOT "tape-out
clean". Never claim otherwise in a report.

## 3. DRC violations spike after `addFiller` / `ecoRoute`

**Cause:** Filler cells introduced new spacing violations, or ECO routing created a short.
**Fix:** Re-run Innovus `routeRepair` / `ecoRoute -fixDRC`, then re-run verify. Loop up to
5 iterations (bba-guru-pd's budget). If still dirty, the floorplan is too congested.

## 4. `verifyConnectivity` fails with "unconnected pin"

**Cause:** A pin in the floorplan has no route reaching it — usually an IO pin placed on the
wrong edge, or a macro pin blocked by power straps.
**Fix:** Check `conn_<stamp>.rpt` for the offending net. Re-run `editPin` (bb-create-floorplan)
or add a routing blockage exception.

## 5. `verifyGeometry` flags off-grid shapes

**Cause:** A manual `editPin` / `ecoAddRepeater` placed a shape off the manufacturing grid, or
a custom via landed on a half-grid.
**Fix:** Snap shapes to the ASAP7 grid (DBU precision 1000 DBU/µm, so grid = multiples of the
DBU pitch). Re-run.

## 6. Logical LVS expected here but mode=lvs only does connectivity

**Cause:** This skill's mode=lvs runs `verifyConnectivity` (physical), NOT RTL↔netlist
equivalence. Conflating them misses logic bugs.
**Fix:** For logical equivalence, call **bb-invoke-conformal** explicitly. This skill's report
notes the delegation. Both checks are required for full sign-off.

## 7. License checkout fails

**Cause:** Innovus seat busy.
**Fix:** `lmstat -a -c $CDS_LIC_FILE`. `LICENSE_CHECKOUT_FAILED` → `escalate-user`.

## 8. `verify_drc` reports 0 violations but report is empty

**Cause:** `verify_drc` silently skipped because no routing was loaded (restoreDesign failed or
design is pre-route).
**Fix:** Confirm the `.enc` is the post-route save. Check log for restoreDesign errors. An empty
`drc.rpt` with "exit:0" is suspicious — parse flags `valid` based on report existence.

## 9. Standalone Quantus/Voltus complain this skill didn't extract SPEF

**Cause:** This skill does NOT run extractRC (that's bb-invoke-quantus) or IR analysis
(bb-invoke-voltus). They're separate leaf tools.
**Fix:** Pipeline order: route → bb-invoke-quantus (SPEF) → bb-invoke-voltus (IR) →
bb-invoke-physverify (DRC). Each is independent.

## 10. GDS streamOut fails DRC that Innovus DRC didn't catch

**Cause:** streamOut merges the ASAP7 GDS library, which can introduce foundry-rule violations
(absent from the LEF abstract Innovus DRC'd against).
**Fix:** This is exactly the in-flow vs sign-off gap (#2). Run Pegasus/Calibre on the streamed
GDS when licensed. On this box, accept the risk and document it.

## 11. Antenna violations reported (when -noAntenna omitted)

**Cause:** Long metal lines gate-charge transistors during etch; ASAP7 has antenna rules.
**Fix:** Either pass `-noAntenna` (the skill's default — antenna is a separate concern usually
handled in routing), or add antenna diodes / jumpers via `ecoAddRepeater`. If antenna is in the
report, treat each as a real DRC violation.
