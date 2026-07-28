# Xcelium (xrun) Flags Quickref — cadence_harness

Canonical flag set rendered by `render_xcelium_sh.py`. Reference when debugging or hand-tuning
an xrun invocation. Version: **xrun 26.03-a081** (`xrun -version`). All flags below verified
against live `xrun -helpall`.

> ⚠️ xrun 26.03 does **not** accept several flags that look familiar from VCS/Verdi/yosys:
> there is **no** `-debug_access+all`, `-covdir`, `-defined_vcd_file`, `-sdf_max`, or
> `-sdf_max_file`. Passing any of them aborts at option-parse with
> `xrun: *SE,BDOPT: Unknown option`. The corrected forms are below.

## Core compile+sim flags

| Flag | Purpose |
|------|---------|
| `-f <filelist>` | read file list (one path per line; `+incdir+`/`+define+` allowed) |
| `-v <file>` | read a Verilog source (gate-level netlist / cell lib) |
| `-top <module>` | top-level module to elaborate |
| `-sv` | SystemVerilog language |
| `-uvm` | preload Cadence UVM library (`$UVM_HOME`) — do NOT set `-uvmhome` to OSS |
| `-access +rwc` | read/write/connect access — **required for waveform visibility & peek/poke** |
| `-timescale 1ns/1ps` | default timescale for modules without one |
| `-debug` | Specman debug (≈ `-access +rw`); not needed for VCD — visibility is `-access +rwc` |
| `-l <file>` | xrun compile/sim log path (the canonical sim log) |

## Coverage flags (compile-time — populates cov_work/)

| Flag | Purpose |
|------|---------|
| `-coverage all` | turn on block + expression + toggle + FSM + functional coverage |
| `-coverage b/e/t/f/a` | block / expression / toggle / FSM / functional individually |
| `-covworkdir <dir>` | coverage database directory (default `cov_work/`) |
| `-covdut <hier>` | restrict coverage to a DUT instance (cuts DB size) |

> `none` is **not** a valid `-coverage` value (`*F,INVCOT`); to disable coverage, emit no flag.
> Collection of the coverage report (`imc -exec`) is **delegated to bb-collect-coverage**;
> here we only *compile* with `-coverage all` so `cov_work/` is populated.

## Waveform flags

| Flag | Purpose |
|------|---------|
| — | VCD is driven by the **testbench** (`$dumpfile("<stamp>.vcd"); $dumpvars;`). xrun has no `-defined_vcd_file`; visibility of those signals comes from `-access +rwc`. |
| `-input <tcl>` | run a TCL/`probe` script (custom dump scope / run control) |
| `-probe` | interactive probe points (Verdi/SimVision) |

## Gate-level SDF flags (mode=gate)

| Flag | Purpose |
|------|---------|
| `-sdf max:<inst>=<file.sdf>` | instance-precise max-delay back-annotation (what this harness renders) |
| `-sdf max:<file.sdf>` | whole-design max-delay annotation (instance omitted) |
| `-sdf min:<inst>=<file>` / `-sdf typ:...` | min / typ corner annotation (rarely used @ ASAP7) |
| `-sdf_cmd_file <file>` | file of SDF annotation commands (most flexible; recommended in Gotcha #3) |
| `-sdf_file <file>` | specify the SDF annotation file (whole design) |
| `-sdf_no_warnings` | suppress SDF warning noise (optional) |
| `-y <dir> +libext+.v` | cell-library search dir + extension (ASAP7 `$SC7P5T_28/Verilog`) |

> There is **no** `-sdf_max` / `-sdf_max_file` / `+sdf_verbose` in xrun 26.03 (those abort with
> `*SE,BDOPT`). Use the `-sdf <min|typ|max>:<inst>=<file>` form or `-sdf_cmd_file`.

## UVM / runtime plusargs

| Flag | Purpose |
|------|---------|
| `+rand_seed=<N>` | random seed (reproducibility) |
| `+UVM_VERBOSITY=UVM_HIGH` | UVM verbosity |
| `+UVM_TESTNAME=<test>` | select UVM test (overrides `run_test()`) |
| `-uvmhome <dir>` | override UVM install (default: Cadence-bundled — leave it) |

## Version check (run_xcelium.py)

```bash
xrun -version | head -3     # must contain "26.03"
```

## Exit code conventions

| rc | meaning |
|----|---------|
| 0 | clean `$finish` |
| 1 | compile/elab error (`*E`/`*SE`/`*F`) or non-clean exit |
| 124 | `timeout` killed the run → `XCELIUM_TIMEOUT` |

> `xrun: *SE,BDOPT: Unknown option` (a bad flag) → `XCELIUM_BAD_OPTION` in `run_xcelium.py` and
> is counted as a compile error by `parse_sim_log.py`.
