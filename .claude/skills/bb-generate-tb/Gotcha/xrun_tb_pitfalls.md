# xrun / Xcelium Testbench Pitfalls (cadence_harness)

Known failure modes of `bb-generate-tb` (xrun lint) and their fixes.

## 1. `xrun -lint` exits 0 despite warnings

**Cause:** xrun treats `*W` (warning) as non-fatal. A "clean" exit code does
not mean the TB is warning-free.
**Fix:** `parse_tb_lint.py` scans the log for `xmvlog: *E,` lines directly;
`lint_clean` requires exit 0 AND zero `*E` lines. Warnings are reported in
`warnings[]` but do not block.

## 2. xrun writes `INCA_libs/` into a read-only CWD and aborts

**Cause:** xrun's default compile cache is CWD-relative; if the design dir is
read-only the lint fails before any source is parsed.
**Fix:** the parser passes `-xmlibdir <out_dir>/xrun_cache_<stamp>` so the
cache lives next to the lint log.

## 3. `UVM_PKG_PATH` not set → `cannot find uvm_pkg.sv`

**Cause:** Xcelium ships UVM inside its install tree, but `xrun -lint` does not
auto-include it unless `-uvm` is passed.
**Fix:** for UVM-style TBs, `bb-invoke-xcelium` passes `-uvm` (or
`-uvmhome $XCELium/.../uvm`). The TB lint here is structural; if UVM resolution
errors appear, gate them — they are not TB-generation bugs. (Future: add
`-uvm` to the lint invocation when the harness confirms the UVM path.)

## 4. `$finish` without `$stop` flagged as "no termination"

**Cause:** the structural check looks for `$finish` OR `$stop` as a literal
substring. A TB that calls a `task` which wraps `$finish` is not seen.
**Fix:** the generated `tb_top.sv.tmpl` always emits `$finish;` directly in
the `initial` block; do not refactor it into a task without updating the
template.

## 5. xmvlog version mismatch vs Xcelium 26.03

**Cause:** another Xcelium on PATH (older 19.x / 21.x) shadowed by `BB_CAD_ENV`.
**Fix:** the parser probes `xrun -version` after sourcing `$BB_CAD_ENV`. If the
version string does not contain `26.03`, treat as `XRUN_NOT_FOUND` and fall
back to structural lint (the guru gets a clear signal).

## 6. Python co-simulation TBs are retired

**Cause:** the harness no longer accepts cocotb/Python co-simulation as a new
TB generation mode. It produced a separate runtime stack and did not align with
the current IMC-free coverage policy.
**Fix:** reject `tb_style=cocotb`. Use `engine=verilator` for a C++ TB and real
`verilator_coverage`, or `engine=xcelium` for SystemVerilog/UVM when IMC is
available.

## 7. file_list missing → structural-only lint

**Cause:** if `file_list.f` is not provided (e.g. TB generated before
`bb-find-module-deps`), xrun cannot compile.
**Fix:** the parser falls back to structural-only lint and sets
`error="FILE_LIST_NOT_FOUND: structural-only lint"`. The guru should ensure
`bb-find-module-deps` runs first.

## 8. Verilator→xrun semantic differences

The open-source TB lint used `verilator --lint-only` which is stricter on
synthesizable constructs but laxer on verification constructs. Xcelium/xmvlog
is the opposite: it fully supports UVM/SVA/classes (IEEE 1800.2) but flags
synthesis-only idioms in TBs. Expect different lint profiles — this is fine for
TBs (which are verification code).
