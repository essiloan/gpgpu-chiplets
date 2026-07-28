# JasperGold checklint / xrun fallback Pitfalls (cadence_harness)

Known failure modes of `bb-check-lint` and their fixes.

## 1. JasperGold `Checking out license` then abort

**Cause:** no JasperGold license seat (`CDS_LIC_FILE` wrong or seats in use).
JasperGold is a separately-licensed formal tool, more constrained than
Genus/Xcelium.
**Fix:** the driver detects `license|cannot find|command not` in the JG log and
auto-falls back to `xrun -lint`. If xrun *also* fails, `error=LINT_ENGINE_UNAVAILABLE`
→ escalate-user. Do not retry silently.

## 2. `checklint` needs an `elaborate -top` target

**Cause:** without a top module, JasperGold cannot resolve the hierarchy, so
`checklint` degrades to syntax-only.
**Fix:** pass `top_module` in the input args. The rendered TCL only calls
`elaborate -top` when `TOP_MODULE` is set; otherwise it logs
`JASPERGOLD_LINT: syntax-only` and you lose semantic lint. The xrun fallback
does not need a top and is the safer path for leaf-only syntax checks.

## 3. xrun `-lint` exits 0 even when warnings present

**Cause:** xrun `-lint` treats `*W` (warning) as non-fatal and returns 0.
**Fix:** the parser does NOT key off exit code — it scans the log for `*E`/`*W`
lines directly. `src_clean` is driven by `errors[]`, not the return code.

## 4. xrun needs an `xmlibdir` to avoid write-protected incdir errors

**Cause:** xrun writes a `INCA_libs/` / `xrun_cache/` directory into CWD. If the
design dir is read-only, xrun aborts before linting.
**Fix:** the rendered driver passes `-xmlibdir <out_dir>/xrun_cache_<stamp>` so
the cache lives next to the lint log.

## 5. JasperGold finding block layout varies across versions

**Cause:** JasperGold 2026.03 prints `--- Finding: 'F1' 'Error' 'rule' ---`,
older 2022.x prints `Finding #1 (Error, rule)`. The parser's regex tolerates
both via the flexible `---?\s*Finding[: ]+` header.
**Fix:** if a new JasperGold version changes the layout and the log is non-empty
with zero parsed diagnostics, the parser returns `status=error` (fail-closed)
rather than a false clean. Update `JG_FINDING_HDR` in `parse_lint.py`.

## 6. TB verification constructs flagged as errors

**Cause:** JasperGold reports `INITIAL_IN_RTL`, `CLASS_IN_RTL`,
`COVERGROUP_IN_NON_UVM` for `*_tb.sv` files even though TBs legitimately use them.
**Fix:** the rule TCL `waive -rule ... -regexp {.*_tb\.sv}` suppresses these for
TB files only. Never add a global waive — src must keep full coverage.

## 7. `source $BB_CAD_ENV` silently no-ops

**Cause:** `BB_CAD_ENV` unset and the default path `.claude/scripts/cadence_env.sh`
does not exist on this box.
**Fix:** the driver tests `-f` before sourcing; if neither engine is on PATH,
both `run_jaspergold` and `run_xrun_fallback` log `*_SKIP` and the script exits
with `BOTH_ENGINES_FAILED`. The harness should ensure `cadence_env.sh` is
present (see `cadence_tool_versions.md`).

## 8. Verible vs JasperGold semantic difference

The open-source verible linter was a *style* linter (line-length, naming); it
caught few semantic bugs. JasperGold checklint is a *formal* lint and catches
real semantic bugs (latch inference, width mismatch, contention) that verible
missed. Expect MORE findings on first run — this is a quality improvement, not
a regression. The 3-iter `bb-rtl-coder` loop handles the additional fix volume.
