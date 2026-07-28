# Conformal LEC Do-File — cadence_harness

Canonical do-file structure rendered by `render_conformal_do.py`. Reference for the agent when
debugging or hand-tuning a Conformal LEC run.

```tcl
# 1. Blackbox modules MUST be declared before read_design
set_black_box -auto -module FakeRAM2.0
set_black_box -auto -module async_fifo_top

# 2. Read golden (RTL or earlier netlist) — direction matters!
read_design -golden -sv {
  rtl/my_top.sv
  rtl/sub.sv
}

# 3. Read revised (synth / post-route netlist)
read_design -revised -verilog {
  synth/netlist.v
}

# 4. Enter LEC mode + scope compared points
set_system_mode lec
add_compared_points -all

# 5. Compare — the mathematical equivalence proof
compare

# 6. Reports
report verification -verbose   > verification.txt
report compare data            > compare_data.txt
report statistics              > statistics.txt
report unmatched_points        > unmatched.txt
```

## Key commands (quick reference)

| Command | Purpose |
|---------|---------|
| `set_black_box -auto -module <m>` | treat a module as opaque (no internals read) |
| `read_design -golden [-sv\|-verilog\|-vhdl]` | load golden side |
| `read_design -revised [...]` | load revised side |
| `set_system_mode lec` | enter LEC mode (vs EQC RTL-vs-RTL) |
| `add_compared_points -all` | scope all compare points (DFF/ports/blackbox outputs) |
| `compare` | run the equivalence proof |
| `report verification` | headline Equivalent / NON-EQUIVALENT verdict |
| `report compare data` | per-point compared/ignored breakdown |
| `report unmatched_points` | points present on one side only (root cause of false mismatches) |

## Golden vs Revised — DIRECTION IS LOAD-BEARING

| Stage | Golden | Revised |
|-------|--------|---------|
| post-synth | RTL (`rtl/*.sv`) | `synth/netlist.v` |
| post-route | `synth/netlist.v` | post-route netlist (exported from Innovus `saveDesign` + `writeVerilog`) |
| post-ECO | pre-ECO netlist | post-ECO netlist |

Flipping the direction does NOT change the verdict for a clean design, but it inverts the
"revised side introduced this" attribution in discrepancy reports, which sends debugging down
the wrong path. The renderer takes golden/revised as explicit ordered args; never swap them.

## Format flags

| Extension | Flag auto-selected |
|-----------|-------------------|
| `.sv` / `.svh` | `-sv` (SystemVerilog) |
| `.v` / `.vg` / `.net` | `-verilog` |
| `.vhd` | `-vhdl` |

Override with `--golden-format` / `--revised-format` if auto-detect guesses wrong (e.g. a
netlist named `.v` that is actually SystemVerilog).

## Compared points — what Conformal proves equivalent

A "compared point" is any output of a: primary output, DFF, latch, blackbox pin, or cut point.
`add_compared_points -all` tells Conformal to prove every such point on both sides is logically
equivalent under all input combinations. `Equivalent` verdict = every compared point matched.

## Version-specific notes (Conformal 25.20-s200 — "CONFORMAL AI STUDIO" build)

This box's `lec` is the **AI-STUDIO** build. Two non-obvious flags are load-bearing (verified
2026-07-10); without them LEC cannot run here:

- **Invocation**: `lec -LPGXL -TCLmode -NOGui -Dofile <dofile> </dev/null`
  - `-LPGXL` checks out the OWNED `Conformal_Low_Power_GXL` license. The build's default checkout
    target is `CFMA_Basic`, which is **NOT** in this server's entitlement → without `-LPGXL` it
    prints `// License check failed!` (LMF-02005) and exits 127.
  - `-TCLmode` is required: the default interpreter rejects classic Conformal verbs — even
    `puts` → "Unknown command". Under Tcl mode `read_design`, `set_system_mode`, `compare` all
    resolve normally.
  - `</dev/null`: Tcl-mode `exit` prompts "Do you really want to exit" on closed stdin → rc=2.
    The rendered do-file omits the trailing `exit`; EOF exits clean at rc=0.
- **License feature**: `Conformal_Low_Power_GXL` (checked out via `-LPGXL`), NOT `CFMA_Basic` /
  `Conformal_LEC`. Live `lmstat` shows 50 issued; expires 31-jul-2026.
- **Report verbs** are underscored and use `redirect` (no shell `>`): `report_verification`,
  `report_compare_data`, `report_statistics` are valid; `report_unmatched_points` and
  `report_analyzed_points` are "invalid command name" in this build and are omitted. An invalid
  verb ABORTS the do-file at that line, so any report placed after it never runs.
- **read_design** must be single-line without Tcl braces: `read_design -golden -sv top.v`. Under
  `-TCLmode` the brace form `read_design -golden -sv { top.v }` passes a literal whitespace-bearing
  string as one arg and the file is not found.
- For RTL-vs-RTL equivalence without a netlist, use `set_system_mode lec` (still LEC); true
  RTL↔RTL EQC uses `set_system_mode eqc` but is rarely needed in this flow.
