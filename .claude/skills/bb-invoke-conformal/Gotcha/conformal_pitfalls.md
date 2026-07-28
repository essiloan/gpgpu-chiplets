# Conformal LEC Pitfalls (cadence_harness)

Known failure modes of `bb-invoke-conformal` and their fixes.

## 1. NON-EQUIVALENT on a clean design — blackbox not declared

**Cause:** Conformal tried to read the internals of a hard IP / FakeRAM2.0 / IO cell and found
the RTL behavioral model doesn't match the gate-level blackbox.
**Fix:** Add every blackbox module to `--blackbox-list` (one module per line). The renderer
emits `set_black_box -auto -module <m>` for each. ASAP7 designs almost always need FakeRAM2.0
blackboxed (no SRAM library — see `asap7_cadence_assets.md`).

## 2. Golden vs Revised swapped

**Cause:** Caller passed `--revised-netlist` for the RTL and `--golden-netlist` for the netlist.
Verdict may still be "Equivalent" but every discrepancy's "revised introduced" attribution is
inverted, sending the debugger after the wrong side.
**Fix:** Golden = the trusted reference; Revised = the thing being checked.
- post-synth: golden=RTL, revised=netlist.v
- post-route: golden=netlist.v, revised=post-route netlist
Never swap. The skill refuses to guess — both args are mandatory.

## 3. `Unmatched Points` > 0 but verdict shows "Equivalent"

**Cause:** Conformal reports the verdict over *matched* points only. Unmatched points (present
on one side, missing on the other) are a separate failure even when compare succeeds.
**Fix:** `parse_conformal.py` sets `match=false` if `unmatched_points > 0`. Investigate via
`report unmatched_points` — usually a module missing from one side, or a renamed register
(see #4).

## 4. Register renamed by synthesis → unmatched DFF

**Cause:** Genus retiming / naming changes flip-flop instance names between RTL and netlist;
Conformal can't auto-pair them.
**Fix:** Add naming-mapping guidance or `rename` rules in the do-file. For one-off cases, accept
the unmatched point if `report compare data` shows it is functionally paired. For systematic
retime, disable retiming in Genus (`set_db syn_global_retime false`) for the LEC pass.

## 5. `cannot read design` / `parse error` on `-sv` file

**Cause:** Format flag mismatch — a `.v` file containing SystemVerilog read as `-verilog`, or
vice versa.
**Fix:** Override `--golden-format sv` (or `verilog`). Auto-detect uses the extension, which is
wrong when a netlist is saved as `.v` but contains SV constructs.

## 6. License checkout hangs / fails

**Cause:** This box's `lec` is the **AI-STUDIO** build. Its default checkout target is
`CFMA_Basic`, which is **NOT** in the entitlement; only `Conformal_Low_Power_GXL` is licensed.
Without `-LPGXL` you get `// License check failed!` (LMF-02005) and rc=127.
**Fix:** the harness always invokes `lec -LPGXL -TCLmode …` so the OWNED
`Conformal_Low_Power_GXL` is checked out. If you still see `LICENSE_CHECKOUT_FAILED`, that means
`Conformal_Low_Power_GXL` itself has lapsed (license expires 31-jul-2026) or `$CDS_LIC_FILE` is
unreachable — `lmstat -c $CDS_LIC_FILE -a | grep Conformal` (note: use the conformal-tree `lmstat`;
the vdebug-tree one on PATH is a dead symlink). `escalate-user` (not auto-fixable).

## 7. `lec` exits 127 with "Unknown command puts" / "Unknown command read_design"

**Cause:** the AI-STUDIO build's DEFAULT interpreter is not the classic Conformal shell — even
`puts` is unknown. `read_design`/`set_system_mode` only resolve under Tcl mode.
**Fix:** always pass `-TCLmode` (the harness does). Also: in Tcl mode `read_design` must be
single-line without braces (`read_design -golden -sv top.v`), report verbs are underscored
(`report_verification`) and file output goes via `redirect <f> { … }`, and there is no trailing
`exit` (use `</dev/null`).

## 8. Timeout on a huge flat design

**Cause:** Comparing a multi-million-gate flat netlist pairwise.
**Fix:** Use hierarchical compare (`set_option -tree`) or split the design. Increase
`BB_CAD_TIMEOUT_BB_INVOKE_CONFORMAL`.

## 9. `set_system_mode lec` rejected — wrong tool mode

**Cause:** Conformal started in EQC or setup-only mode (or not in `-TCLmode` on this build).
**Fix:** The do-file explicitly calls `set_system_mode lec` after both designs are read. If you
hand-edit, keep the order: read → set mode → add points → compare, and run under `-TCLmode`.

## 9. Post-route mismatch after Innovus ECO

**Cause:** Innovus `ecoRoute` / `optDesign` actually changed logic (e.g. added buffers / gate
swaps that aren't functional-equiv by construction), OR the post-route netlist export dropped a
module.
**Fix:** Re-export with `writeVerilog -hierarchy` from Innovus; rerun LEC. If mismatch persists,
the ECO is real → `pd-needs-fix`.
