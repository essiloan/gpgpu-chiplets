# JasperGold SGL/TCL — cadence_harness

Canonical TCL structure rendered by `render_jaspergold_tcl.py`. Reference for the agent when
debugging or hand-tuning a JasperGold run across the three modes (property / cdc / lint).

## Common header (all modes)

```tcl
clear
read_file -sv -f file_list.f          ;# design read INSIDE the TCL (version-robust)
elaborate -top my_top
```

## Property mode — SVA proof

```tcl
include properties.sva                ;# the assertions / covers under proof
check_cov                             ;# cheap coverage pre-check
prove -all -time_limit 1800s          ;# the formal proof (bounded by prove_timeout)
report_properties -verbose > properties.txt
report_cov -verbose          > cov.txt
```

| Status keyword | Meaning | Pipeline action |
|---------------|---------|-----------------|
| `proved` (proven) | property holds for ALL inputs | accept |
| `falsified` | counterexample found → **RTL bug** | `rtl-needs-fix` with CE waveform |
| `unknown` | engine ran out of time / over-abstracted | add abstraction, raise timeout, split |
| `covered` | cover property reachable (a good test exists) | accept |
| `vacuous` | proven but never triggered (dead code / reset killed it) | review — often hides a bug |

## CDC mode — clock-domain crossing

```tcl
;# one set_clocks per domain (from MAS clock_plan)
set_clocks -clock {"clk_a"} -reset {"rst_a_n"}
set_clocks -clock {"clk_b"} -reset {"rst_b_n"}

check_cdc
report_cdc -verbose > cdc.txt
```

JasperGold CDC formally proves every inter-domain signal is either synchronized (2ff-sync CBB)
or has a documented exception. This **replaces** bb-check-cdc's pyverilog AST heuristic with a
real formal engine. Reported violation families:

| Family | Meaning |
|--------|---------|
| `missing synchronizer` | signal crosses domains with no 2ff-sync → must add CBB |
| `reconvergent` | multi-bit signal synchronized bit-by-bit → data coherency risk |
| `multi-cycle` | path needs N-cycle handshake, not just a flop |
| `reset domain` | reset not synchronized to its clock domain |

## Lint mode

```tcl
checklint
reportlint -verbose > lint.txt
```

Catches full-case / parallel-case mismatches, inferred latches, width mismatches, etc. — same
role as bb-check-lint's verible path but with formal-grade precision.

## Key commands (quick reference)

| Command | Purpose |
|---------|---------|
| `read_file -sv -f <f>` | load SystemVerilog design |
| `elaborate -top <m>` | elaborate the top module |
| `set_clocks` | declare a clock + reset domain (CDC) |
| `check_cov` | coverage pre-check |
| `prove -all -time_limit <s>` | run the formal proof |
| `check_cdc` | formal CDC analysis |
| `checklint` | RTL lint |
| `report_properties` / `report_cdc` / `reportlint` | mode-specific reports |

## Invocation

```bash
jaspergold -worker_thread N -f file_list.f -tcl jg_<stamp>.tcl
```

The design is read inside the TCL via `read_file -f`, so the run is robust against
version-specific command-line `-f` interpretation. `-worker_thread N` parallelizes the proof
(default = nproc).

## Version-specific notes (JasperGold 2026.03 FCS)

- License feature name: `JasperGold` (single feature covers property/cdc/lint).
- Headless: no GUI flag needed; `-tcl` runs batch.
- For very large designs, gate-level formal proof is often infeasible → use RTL proof +
  Conformal LEC for the gate-equivalence leg.
