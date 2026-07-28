# Xcelium (xrun) Pitfalls — cadence_harness

Known failure modes of `bb-invoke-xcelium` and their fixes.

## 1. `No DISPLAY` / GUI hang when run headless

**Cause:** xrun tries to spawn SimVision GUI by default on some flows.
**Fix:** The runner invokes under `timeout bash <script>` with no DISPLAY; xrun itself is
batch-mode by default (unlike `genus`). If a stray `-gui` sneaks in from a hand-edited script,
remove it. Never add `-gui` in a regression.

## 2. Signals missing from VCD / Verdi shows "no visibility"

**Cause:** `-access +rwc` not passed. Without it Xcelium optimizes away internal nets and the
waveform is empty.
**Fix:** ALWAYS pass `-access +rwc -debug_access+all` (the renderer does). For RTL sim this is
cheap; only drop it for a load-test where you never look at waves.

## 3. SDF annotation silent / gate-level sim all-X

**Cause:** SDF not annotated to the right instance, or cell models missing.
**Fix:**
- Use the instance form `-sdf_max /tb_top/dut=top.sdf` (renderer default), not the global
  `-sdf_max_file` alone — the latter annotates the *testbench* top and misses the DUT.
- Verify `$SC7P5T_28/Verilog/*.v` is on `-y` + `+libext+.v` so the ASAP7 cell primitives
  (`INVx1_ASAP7_75t_R`, `DFFHQNx4_ASAP7_75t_SL`, …) resolve.
- Keep `+sdf_verbose` on — `Warning: sdf ... no matching cell` is the smoking gun.

## 4. `cov_work/` empty → bb-collect-coverage fails downstream

**Cause:** Sim compiled without `-coverage all`, or never reached `$finish` (compile error).
**Fix:** Confirm `enable_coverage=true` (ASAP7 default). If sim crashed at elab, no coverage DB
is written — fix the RTL error first (`xmvlog: *E`). The parser flags `cov_dir=None` when the
directory is absent.

## 5. UVM library mismatch / `*E,SVDEF: unresolved module uvm_pkg`

**Cause:** Old flow points `-uvmhome` at an OSS UVM install.
**Fix:** Use `-uvm` alone (Cadence-bundled UVM at 26.03). Do NOT combine `-uvm` with
`-uvmhome $UVM_HOME` pointing at the Accellera source — the bundled one is version-locked to
the simulator.

## 6. `xmvlog: *E,SYNTCH` / elaborate error on `unique`/`priority`

**Cause:** SystemVerilog construct the elaborator rejects under strict mode.
**Fix:** Usually a real RTL bug — open `rtl-needs-fix` with the log line. If it is a TB-only
construct, ensure the TB file is passed as `<tb_top>` (compiled with the same `-sv` flag) and
not mixed into `file_list.f` (which bb-find-module-deps reserves for synthesizable RTL).

## 7. License checkout fails / `Error: License manager`

**Cause:** `CDS_LIC_FILE` wrong or all Xcelium seats in use.
**Fix:** `lmstat -a -c $CDS_LIC_FILE`. Classified as `LICENSE` → `escalate-user` (not auto-fixable).

## 8. Timeout on long regression (124)

**Cause:** Many seeds / many UVM tests in one xrun.
**Fix:** Split per-seed runs (caller loop), or raise `BB_CAD_TIMEOUT_BB_INVOKE_XCELIUM`.
Classified as `XCELIUM_TIMEOUT`. Do NOT silently raise the timeout without splitting — a hung
`#1` step in a TB will burn the whole budget.

## 9. VERSION_MISMATCH

**Cause:** `cadence_env.sh` puts a different Xcelium on PATH (e.g. an older `irun` alias).
**Fix:** `xrun -version` must show `26.03`. Fix `BB_CAD_ENV` (default
`.claude/scripts/cadence_env.sh`) — see `references/cadence_tool_versions.md`.

## 10. `$finish at` time not parsed

**Cause:** TB uses `$finish(1)` (prints stats but no standard time line) or stops via `$stop`.
**Fix:** Prefer `$finish(0)` with a `@(final_tick)` print; the parser also accepts the
`at simulation time <N>` and `at time <N>` variants. If `sim_time_ns` is still null, treat the
run as suspect (the TB never reached its end marker).
