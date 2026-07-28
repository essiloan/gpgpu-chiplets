# JasperGold CDC Report Format (2026.03)

Reference for `parse_cdc.py` and the agent when reading CDC findings. Verified against the
shipped examples (`doc/example_jasper_apps/CDC/`).

## How findings are emitted

JasperGold 2026.03 CDC does **not** have a `report_cdc` command. Findings are written as CSV
via `check_cdc -list violations -file <csv> -force` (plus `check_cdc -list pairs …` for the
domain-pair summary). The rendered TCL (`render_cdc_tcl.py`) writes:

- `cdc_findings_<stamp>.csv` — one row per violation (the file `parse_cdc.py --report` reads).
- `cdc_pairs_<stamp>.csv` — source/dest clock-domain pairs (context only).

## `cdc_findings_<stamp>.csv` columns

The exact column headers vary slightly across JG builds; `parse_cdc.py::_detect_columns`
matches by substring so it is robust to header drift. Recognized roles:

| role | matched when header contains |
|------|------------------------------|
| `rule` | `rule` |
| `severity` | `severity` |
| `signal` | `signal` |
| `src` | `source` + (`clock`/`domain`), or `from` |
| `dst` | `dest` + (`clock`/`domain`), or `to` |
| `msg` | `message` / `description` / `desc` |
| `status` | `status` / `waived` |

A row counts as a violation when its severity is error-ish (`error`/`critical`/`fatal`/blank).
Rows whose status contains a waived token (`waived`/`suppressed`/`ok`) are marked waived.

## The CDC flow the rendered TCL uses

```tcl
clear -all
check_cdc -init
analyze -sv <rtl files>
elaborate -top <top>
config_rtlds -rule -parameter {all_clocks_sync_by_default = false}   ;# every clock its own async domain
clock <clk1> -period <ns>                                            ;# from MAS.clock_domains (freq_mhz → ns)
config_rtlds -reset -async <rst> -polarity low                       ;# from MAS resets, if any
check_cdc -extract                                                   ;# run analysis
# ... waivers (MAS cdc_waivers[] + heuristic deck), wrapped in catch ...
check_cdc -list violations -file cdc_findings_<stamp>.csv -force
check_cdc -list pairs       -file cdc_pairs_<stamp>.csv -force
exit
```

> ⚠️ Commands that do **not** exist in JG 2026.03 (the old renderer emitted these and every
> one was rejected): `read_sverilog` (use `analyze -sv`), `check_cdc -include {…}`,
> `check_rdc`, `report_cdc`, `report_rdc`, `cdc_waive`, `reset -signal … -domain …`,
> `set_clock_groups`. RDC is covered within the CDC app via `config_rtlds -reset` declarations
> (there is no standalone `check_rdc`).

## CLI invocation (run_cdc.py)

```bash
jaspergold -cdc -batch -tcl <cdc.tcl>
```

- `-cdc` — launch the CDC app.
- `-batch` — headless (no GUI session server); required for automation (`-no_gui` is the
  no-GUI-but-still-session alternative).
- `-tcl <tcl>` — run the script.
- There is **no** `-f` flag on the `jaspergold` CLI (→ `ESW072 Unrecognized switch`). RTL is
  read inside the TCL via `analyze -sv`.

## Waiver application

In-tool waivers use `check_cdc -waiver -add -reason <r> -comment {…} -filter [check_cdc
-filter -add -regexp -occurrence {<signal pattern>}]`. The heuristic deck
(`assets/cdc_waiver.tcl`) wraps each in a `_cbb_waive` helper so a filter-syntax gap skips
just that line, never the whole run. MAS `cdc_waivers[]` are emitted as authoritative waivers.
On top of in-tool waivers, `parse_cdc.py` re-applies the same heuristic patterns, so a missed
in-tool waiver is still caught. `clean = all violations waived`.

## Common CDC rule tags (JasperGold)

| Rule | Meaning |
|------|---------|
| `CDC_NO_SYNC` | signal crosses an async domain with no synchronizer |
| `CDC_DATA_UNSYNC` | multi-bit bus crossing without FIFO/handshake |
| `CDC_FIFO_ASYNC` | async FIFO structure check |
| `CDC_MUX_*` | mux-synchronizer scheme |
| `RST_*` / `RDC_*` | reset-domain crossing counterparts |
