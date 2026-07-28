# Harness change HV-HARNESS-SWEEP-01 — recorded-harness-bug sweep

- **Change ID**: HV-HARNESS-SWEEP-01
- **Date**: 2026-07-25
- **Type**: cadence-harness sweep (`.claude/**` + `pyproject.toml` + this doc)
- **Authorized by**: user ("详细分析调查当前已知的和记录的全部 harness bug，然后彻底修复"), plan approved
- **Scope**: every OPEN harness defect recorded in memory, `wiki/lessons/`, `doc/cadence_harness/`,
  `.claude/references/`, and the 2026-07-14 verification audit (V-01..V-06). No product RTL,
  ARCH, PRD, MAS, CBB, coverage policy, sealed candidate, or design evidence was touched. No
  pipeline stage advanced; no handoff written.

## Verification gates (all green)

| Gate | Result |
|------|--------|
| `lint_harness.py --check` | **rc=0** — ruff clean (198 py), shellcheck clean (33 sh) |
| `pytest .claude/tests/ -q` | **122 passed, 0 errors** |
| `audit_harness_layout.py --check-surface-integrity` | **valid=true**, failures=[] |
| `pyright` (19 touched files) | **0 errors, 0 warnings, 0 informations** |
| self-runner guards (via wrapper) | 31/31 spine + 18/18 HV-MIRROR-01 + 5/5 release-recovery |

Lint went **606 → 0**. Of the original 606, ~594 were stale-agent-worktree phantoms; the rest
were real and are fixed.

## Wave 0 — noise cleanup (made the lint/audit signal trustworthy)

- **5 stale git worktrees removed** (`.claude/worktrees/agent-*`, 56 MB, all at commit `729457a`,
  dated Jul 15). These were *registered* worktrees, not loose dirs, so removal went through
  `git worktree remove --force` + `prune` + `git branch -D` of the 5 `worktree-agent-*` branches.
  This also eliminated the trigger for the long-standing `audit_harness_layout.py
  --check-surface-integrity` PermissionError crash (previously "pre-existing, unrelated" in
  several HV rounds).
- **`lint_harness.py` scope hole closed** — `_python_files()` only skipped `__pycache__`; a
  `_TRASH_PARTS` guard now also excludes `worktrees/`, `deleted/`, `.trash/`, `run_artifacts/`.
  (HV-F12 fixed the *frame-counting* bug; this closes the *scope* half.)
- **`audit_harness_layout.py`** given the same trash guard, so its python-shebang check no longer
  reports on regenerable scratch.
- **Real ruff findings fixed**: 2× F541 in `validate_json_schema.py`; unused `json` import,
  duplicate `parse_jasper` module import (F811), and 6 dead `out = tmp_path/…` assignments (F841)
  in `scripts/verification/tests/test_parse_jasper.py`; 5× F541 in
  `skills/bb-generate-tb/scripts/parse_tb_lint.py`; unused `os` in the new wall-clock test.
- **`test_parse_jasper.py` shebang** corrected to `#!/home/s8/Babel/.venv/bin/python` (harness
  convention; was the sole real audit finding after the scope guard).
- **pytest collection unblocked** — `.claude/tests/deleted/` (untracked, no live references) moved
  to `.claude/.trash/`; `pyproject.toml` gained a `[tool.pytest.ini_options]` `norecursedirs`
  guard so scratch dirs can never again abort collection.
- **Mixed-convention collection errors resolved** — 3 self-runner scripts
  (`test_arch_h1_spine`, `test_rtl_mirror_typed_semantics`, `test_rtl_release_recovery`) take
  injected `root`/`design` params that pytest mistook for fixtures, producing **18 false errors**.
  A `conftest.py` `collect_ignore` excludes them and a new `test_self_runner_fixtures.py` runs
  each as a subprocess asserting rc=0 — so all **54 guards stay covered** under pytest.

## Waves 1–3 — the recorded defects

| ID | Defect (source) | Fix | Test |
|----|-----------------|-----|------|
| **O1** | `bb-hook-{rtl,verif}-write-scope.sh` carried the exact CWD bug fixed in HV-ARCH-HOOK-01 for the architect hook only: relative `designs/$DESIGN/…` manifest + relative `rtl_ownership.py` + relative `--base`, plus a predictable `/tmp/rtl_ownership_$$.json`. From CWD=`designs/<d>/` every RTL/verif write false-blocked. | Replicated the architect recipe: `project_root()` → fallback to the hook's own `../..` → absolute script + `--base "$ROOT/designs/$DESIGN"` → `mktemp`+`trap`. | `test_rtl_verif_write_scope_hook.py` **8/8** |
| **O6** | V-01 fan-in candidate-binding fail-open. **Found half-applied**: `build_dynamic_fanin` was already fail-closed (null `jc` → stale, §14.2 comment present), but `build_formal_fanin` still had a `frc is not None` escape letting a null candidate binding pass. | Removed the `frc is not None` guard so a null binding is stale when an expectation exists — matching the dynamic side. | `test_verif_fanin_binding.py` **6/6**, mutation-verified |
| **O2** | `bb-hook-verif-bash-runner-policy.sh` documented at `cadence-harness-guide.md:543` and :834 but **absent on disk and unregistered** — verif workers ran without the raw-EDA-binary gate that rtl workers have. | Created it on the **rtl** hook's careful pattern (word-boundary anchors), blocking bare `xrun\|jaspergold\|jg\|verilator\|iverilog\|vvp`, allowing spine-routed commands; registered in `settings.json` PreToolUse/Bash. | `test_verif_bash_runner_policy_hook.py` **27/27** (13 anti-false-positive cases) |
| **O14** | HV-EMIT-01 emitter regression was not machine-prevented: `formal`/`test_package` used `load() → {}`, so a stage that produced evidence but never emitted its report became a silent empty stage — indistinguishable from a legitimately skipped one (observed in run-1784907886). | Added typed `StageReportMissing` (`code="STAGE_REPORT_MISSING"`) + `_stage_ran()` evidence probe + `load_conditional()`: evidence-present + report-absent ⇒ typed blocker, exit 2 with JSON remediation instead of a bare traceback. A stage that never ran still legally yields `{}`. | `test_release_flow_join_stage_guard.py` **8/8**, mutation-verified |
| **O7** | V-02 owner-boundary guard vacuous (monotonicity already forces `reviewed=true` when closed) and `_NON_DYNAMIC_OWNERS` missing `dft/ppa/pkg/kpi`. | Owner set expanded; guard now requires a non-empty `evidence_ids` to back a closed non-dynamic requirement. | `test_verif_requirement_closure_owner.py` **17/17**, two mutation faces |
| **O5** | JasperGold treats `set_per_property_time_limit` as advisory (properties ran 12× the limit before a manual kill); no external watchdog. | External wall-clock watchdog in `rtl_job_runner.py` with process-group `killpg` + grace→SIGKILL; timeout reports `timed_out`, never a pass. | `test_rtl_job_runner_wall_clock.py` |
| **O13** | `bb_test_end()` unconditionally `$finish` on PASS — the first passing test terminated sim and hid the remaining 6/7. | `parse_tb_lint.py` structural check flags `$finish/$stop` inside a `bb_test_end` helper as HIGH ("record, do not steer"). | `test_tb_lint_bb_test_end_no_finish.py` |
| **O8** | V-03: a cover goal named in `must_prove` could never satisfy (required `status=="proven"`); `bounded` was lumped into `undetermined`. | `_mp_satisfied()` — cover satisfied by `covered`, assert by `proven`; `bounded` is its own metric bucket and never counts as proven. | `test_verif_spine_sweep_fixes.py` (O8 group), mutation-verified |
| **O9** | V-04: `STAGE_DEPS["coverage"]` hardcoded `["dynamic","formal"]`, so a no-formal profile blocked coverage → release forever while fan-in auto-passed formal. | `profile.formal_required` threaded into a per-profile `stage_deps`; the formal dep is dropped and the formal stage is not scheduled when not required. | `test_verif_spine_sweep_fixes.py` (O9 group), mutation-verified |
| **O10** | V-05: `promote_release._exact_copy` used non-atomic `write_bytes` — a crash mid-promotion could leave a partial "accepted" file. | tempfile + sha verify + `os.replace`, with `finally` cleanup of the temp. | `test_verif_spine_sweep_fixes.py` (O10 group), mutation-verified |
| **O11** | V-06: `probe_capabilities` recorded only that a name resolved, not which bytes answered. | `_binary_digest()` adds `binary_sha256` (bounded read, never raises). | `test_verif_spine_sweep_fixes.py` (O11 group) |
| **O12** | Lesson claimed `parse_verilator._verdict` was still case-sensitive. | **No code change needed** — lines 73/76 already carry `re.IGNORECASE`. The lesson was stale; marked resolved. | `test_parse_verilator_case_insensitive.py` |

`O4` (hooks referencing `designs/$DESIGN` relatively) is subsumed: the two hooks that actually
invoked an authority script by relative path were O1; the remainder do not resolve authority
scripts by CWD, so no further change was warranted.

## Findings worth recording

1. **V-01 was half-applied, and the audit ledger said "open" for the whole item.** The dynamic
   fan-in had been fixed (with a §14.2 comment) while the formal side kept its escape hatch. A
   coarse open/closed ledger entry hid a half-live defect. Per-call-site status beats per-item.
2. **My own O14 fix contained a real bug that its test caught**: the typed handler did
   `json.dumps({... "path": exc.path ...})` with a `PosixPath`, raising
   `TypeError: Object of type PosixPath is not JSON serializable` — so the guard fired but the
   handler crashed and a bare traceback still escaped. Fixed to `str(exc.path)`. An
   error-path fix needs its error path executed end-to-end, not just unit-checked.
3. **Two mutations initially passed and had to be strengthened.** O2's "routed command" cases
   contained no bare EDA token, so the allowlist was never on the decision path — deleting it
   changed nothing. Adding routed commands that *also* carry a word-boundary EDA token
   (`… scheduler.py --design d --tool xrun`) made the allowlist load-bearing. A green mutation
   result is a claim about the test, not the fix.

## Out of scope (needs an explicit authority decision)

`verif_audit_findings_2026-07-14` items **V-08/V-09/V-10** are synthesis-stage policy, not verif
harness bugs, and are deliberately untouched:

- **V-08** threshold conflict — synth hardcodes functional==100/line==100/branch≥95/toggle≥90
  (`bba-guru-synthesis.md:78-79`, `gate_runner.py:231-238`) vs profile `system-gpgpu-no-uvm`
  90/80/70, so a profile-passing verif run is rejected by synth. The plan doc says the profile is
  authoritative ⇒ the synth numbers are the stale side, but changing a signoff threshold source
  is a policy call.
- **V-09** `test_report.json` has no producer (`assemble_release.py` writes only
  `verification_release_report.json`).
- **V-10** synth never reads `verification_handoff.json` / never checks `rtl_candidate_id` (§18.3).

Also left open by design: the `harness-backlog.md` item "verification write-scope hook must block
`.claude/**` writes". Tightening it would block authorized harness rounds (including this one),
so it needs its own scoped decision.
