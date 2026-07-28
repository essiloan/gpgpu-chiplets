# IMC Coverage Pitfalls (cadence_harness)

Known failure modes of `bb-collect-coverage` (IMC on Xcelium cov_work) and
their fixes.

## 1. `cov_work/` not found

**Cause:** `bb-invoke-xcelium` was not invoked with `-coverage all`, so Xcelium
did not emit the coverage database.
**Fix:** `run_cov.py` returns `error=COV_WORK_MISSING`. Re-run the sim with
`bb-invoke-xcelium -coverage all` (line + branch + toggle + functional). IMC
cannot synthesize coverage data that was never collected.

## 2. IMC `Checking out license` then abort

**Cause:** IMC (like all Cadence formal/sign-off tools) needs a separate
license feature. Xcelium simulation licenses do not always include IMC.
**Fix:** `error=IMC_LICENSE_FAILED` → escalate-user. There is no open-source
fallback for IMC (Verilator's coverage.dat is a different format and cannot be
retrofitted).

## 3. IMC version != Xcelium version

**Cause:** IMC must match the Xcelium that produced cov_work. A mismatched IMC
(e.g. 21.x reading 26.03 cov_work) aborts on load.
**Fix:** `run_cov.py` probes `imc -version` and requires `26.03`
(`cadence_tool_versions.md`). Both tools ship in the same Xcelium install, so
this is normally automatic — it breaks only if a second Xcelium shadows PATH.

## 4. `report_summary` table layout varies across IMC versions

**Cause:** the row order / column header changes between IMC releases; the
fraction form (`123/144 85.43%`) vs the percent-only form differs.
**Fix:** `parse_cov.py` tries TWO regexes (`METRIC_RE` for percent-only,
`FRACTION_RE` for hit/total/pct). If a new IMC layout yields zero metrics, the
parser fail-closes (`valid=false`) rather than reporting fake 100%. Update the
regexes when upgrading IMC.

## 5. Functional coverage missing from IMC summary

**Cause:** no covergroup was sampled (the TB never instantiated coverage, or
the sim died before sampling). IMC reports functional as N/A.
**Fix:** `parse_cov.py` falls back to the sim log's `Coverage: <pct>%`
lines. If those are also absent → `valid=false`. Fix the TB to actually sample
the covergroups (`cg_inst.sample()` / `option.per_instance = 1`).

## 6. `report_bins -uncovered` empty despite <100% functional

**Cause:** IMC only lists bins at the granularity you request; `-level all` is
required to recurse into covergroup instances.
**Fix:** the rendered TCL always passes `-level all`. If you hand-edit the
TCL, keep `-level all` or `uncovered_bins[]` will be incomplete.

## 7. Toggle coverage inflated by constant signals

**Cause:** tied-off signals show 50% toggle (one transition at sim start);
ASAP7 RTL often has constants.
**Fix:** exclude via `-toggle_exclude` in `bb-invoke-xcelium`'s compile TCL,
NOT here. The 90% floor tolerates the inflation; do not waive real toggles.

## 8. Defensive error-handling branches unreachable

**Cause:** `case default` / `else` paths for illegal states never fire in
directed tests. Branch coverage stalls at 80-90%.
**Fix:** the 95% floor (CR-6) tolerates this. For documented unreachable bins,
add a directed test or a `// coverage off` pragma in the RTL and document the
waiver. The `meets_target=false` → optimization-loop path handles iteration.

## 9. Verilator→IMC metric equivalence

The four metrics are 1:1 between Verilator coverage.dat and IMC:
  L (Verilator line)    ↔ line (IMC)
  B (Verilator branch)  ↔ branch (IMC)
  T (Verilator toggle)  ↔ toggle (IMC)
  F (Verilator user)    ↔ functional (IMC covergroup)
Output Contract is therefore identical — only the parser changed.
