# JasperGold Superlint TCL — bb-check-lint REFERENCE DECK (cadence_harness)
#
# ┌───────────────────────────────────────────────────────────────────────────┐
# │ THIS FILE IS A REFERENCE TEMPLATE, NOT THE FILE JASPERGOLD ACTUALLY RUNS.  │
# │ render_lint_sh.py GENERATES a concrete, self-contained per-run copy into   │
# │ the run dir (jg_superlint_<stamp>.tcl) with the real `analyze -sv "<path>"`│
# │ and `elaborate -top <top>` lines already substituted (Tcl-safe quoted).    │
# │ Sources are NOT read from environment variables — the previous            │
# │ $env(SRC_FILES)/$env(TOP_MODULE) contract was a silent input-break and is  │
# │ removed. See the development plan §4.2/§4.3.                                │
# └───────────────────────────────────────────────────────────────────────────┘
#
# Invoked headless by the rendered driver as:
#   jaspergold -batch -tcl jg_superlint_<stamp>.tcl > jg_lint_<stamp>.log 2>&1
#
# API: Jasper 2026.03 uses `check_superlint` (NOT the obsolete `checklint` /
# `report_checklint`, which no longer exist and produced the false-green bug).
# Official reference on this box:
#   .../jasper/2026.03/jasper_2026.03/doc/HTML/doc/jasper_command_reference/check_superlint.html
#   .../jasper/2026.03/jasper_2026.03/doc/example_jasper_apps/Superlint/
#
# ── Marker contract ──────────────────────────────────────────────────────────
# The generated deck emits `BB_*` marker lines that parse_lint.py keys off as
# COMPLETION EVIDENCE. Absence of a marker is treated as failure (fail-closed):
#   BB_SUPERLINT_INIT_DONE
#   BB_ANALYZE_DONE:<n_files>          (only after every analyze -sv succeeded)
#   BB_ELABORATE_DONE:<top>            (only after elaborate -top succeeded)
#   BB_SUPERLINT_EXTRACT_DONE
#   BB_SUPERLINT_REPORT_DONE:<csv_path>
#
# ── Concrete deck skeleton (what the renderer emits) ─────────────────────────
#
#   check_superlint -init
#   puts "BB_SUPERLINT_INIT_DONE"
#
#   analyze -sv "<path/to/a.sv>"
#   analyze -sv "<path/to/b.sv>"
#   ...
#   puts "BB_ANALYZE_DONE:<n_files>"
#
#   elaborate -top <top_module>
#   puts "BB_ELABORATE_DONE:<top_module>"
#
#   # optional clock/reset setup rendered from the profile (structural mode
#   # tolerates missing reset — that is NOT a tool error, only a note):
#   #   clock <clk>
#   #   reset <rst_expr>
#
#   check_superlint -extract
#   puts "BB_SUPERLINT_EXTRACT_DONE"
#
#   check_superlint -report -violation -property -csv -file "<csv_path>" -detailed
#   puts "BB_SUPERLINT_REPORT_DONE:<csv_path>"
#
#   exit -force
#
# ── Waiver mechanism (note only) ─────────────────────────────────────────────
# 2026.03 `check_superlint` does not expose the old `waive -rule ... -regexp`
# directive. Do NOT fabricate waiver commands that this version rejects (a
# rejected command aborts the deck and is reported as tool_error). Authorized
# waivers are instead applied downstream in parse_lint.py against the native
# CSV, and must carry rule/object/rationale/owner/expiry/authorization per the
# development plan §4.6. Until a real 2026.03 waiver API is version-pinned, the
# structural gate treats every reported violation as un-waived.
