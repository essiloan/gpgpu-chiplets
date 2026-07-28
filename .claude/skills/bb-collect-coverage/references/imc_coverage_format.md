# IMC Coverage Format (cadence_harness)

Reference for `parse_cov.py`. Replaces the Verilator `coverage.dat` format doc.

## Data source: Xcelium `cov_work/`

`bb-invoke-xcelium` must compile with `-coverage all` and run the sim; the
result is a `cov_work/` directory containing a **UCIS** coverage database
(observed layout from live xrun 26.03-a081):

```
cov_work/
└── <design>/
    ├── icc_<hash>.ucm          # UCIS coverage model (per-scope binary)
    └── test/
        └── icc_<hash>.ucd      # UCIS coverage data (per-test)
```

(The older `<design>.sbk` / `<design>.cov` / `snps/` layout is from much
older Xcelium releases and is no longer produced on 26.03. `parse_cov.py`
does **not** read these binaries directly — it reads the *text reports* IMC
emits from them; only a future direct-parse path would need to know the
exact layout.)

Without `-coverage all`, `cov_work/` is absent and `run_cov.py` returns
`error=COV_WORK_MISSING`.

## IMC invocation

```bash
imc -covdir cov_work/ -exec cov_report_<stamp>.tcl
```

- `-covdir <dir>` — the Xcelium cov_work directory. (Note: this is the **IMC**
  flag; the **xrun** flag for the same directory is `-covworkdir`.)
- `-exec <tcl>` — run a TCL script in batch mode, then exit.
- `-overwrite` (in the TCL report commands) — clobber stale report files.

## ⚠️ IMC-free coverage: what actually works (probed 2026-07-09)

There is **no xcelium TCL text-report path** on this box. `help coverage` shows only
`-analyze` (invokes IMC), `-code/-fsm/-functional` (controls), `-dump <testname>` (binary UCIS),
and the obsolete `-vplan_analyze`. Every `coverage report -…` form errors
`*E,NEDMOD: missing modifier` — `report` is not a valid subcommand. `-write_metrics` needs a
pre-existing vsof (`*SE,FILEMIS`); `-covdatadump` produces no standalone text. No UCIS python
lib is installed (`pyucis`/`ucis`/`coco` all absent), so the binary `icc_*.u{cm,d}` DB cannot be
parsed in-process.

**Net**: without IMC, line/branch/toggle are **unmeasurable** on this box. The ONE honest
IMC-free metric is **functional %**, which the testbench prints via `$display "Coverage: NN%"`
and `parse_cov.py` reads (`SIM_COV_RE`). When IMC is absent, `run_cov.py --sim-log` surfaces
that functional value (engine `simlog-functional-only (IMC absent)`) and leaves `code_coverage=null`
— never fabricated. Structural coverage stays fail-closed until IMC (or a UCIS parser) is
available. Full probe evidence: `doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md`.

## Report TCL structure

```tcl
load_coverage -domain {line branch toggle functional} cov_work/
report_summary  -metric {line branch toggle functional} -overwrite > cov_summary.rpt
report_bins     -metric functional -uncovered -overwrite > uncovered_bins.rpt
report_instance -metric {line branch toggle} -overwrite > code_cov.rpt
```

## Report formats (what parse_cov.py greps)

### `cov_summary_<stamp>.rpt`

Per-metric percentage, one row per metric:

```
Metric        Coverage
─────────────────────
Line           85.43%
Branch         72.91%
Toggle         61.20%
Functional    100.00%
```

Some IMC versions include hit counts:

```
Line Coverage    123/144    85.43%
Branch Coverage   88/120    73.33%
```

Both forms are matched by `METRIC_RE` / `FRACTION_RE` in `parse_cov.py`.

### `uncovered_bins_<stamp>.rpt`

Functional bins with zero hits:

```
cg_state.bin_idle          0 hits
cg_state.bin_busy          0 hits
Covergroup: cg_ctrl  Bin: bin_err  Hits: 0
```

Two layouts are tolerated by the parser (`BIN_RE_A`, `BIN_RE_B`).

### `code_cov_<stamp>.rpt`

Per-instance line/branch/toggle, used to cross-check the summary totals.

## Functional coverage cross-check

`parse_cov.py` also scans the sim log for `Coverage: <pct>%` lines (Xcelium
`$display` from covergroups). If IMC does not report functional (e.g. no
covergroup was sampled), the sim-log value is used. If both are absent, the
result is `valid=false` (fail-closed — never report 100% from missing data).

## Coverage gate (CR-6, identical to open-source)

```
meets_target = (functional >= 100.0)
           AND (line       >= 100.0)
           AND (branch     >= 95.0)
           AND (toggle     >= 90.0)
```

100% branch/toggle coverage is often unreachable due to defensive
error-handling code; the 95/90 floors allow for documented unreachable bins
while maintaining high quality.

## Metrics → schema mapping

| IMC metric   | test_report.json field        |
|--------------|-------------------------------|
| functional   | `functional_coverage`         |
| line         | `code_coverage.line`          |
| branch       | `code_coverage.branch`        |
| toggle       | `code_coverage.toggle`        |
| (bins)       | `uncovered_bins[]`            |
