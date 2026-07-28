#!/home/s8/Babel/.venv/bin/python
"""Deterministic, pytest-free fixture suite for parse_verilator._verdict() case-insensitivity
(VB-08) and the crash-precedence contract between _verdict() and _completion().

Scope: prove the BB_TEST_END verdict regexes match `verdict=pass`/`VERDICT=PASS`/`Verdict=Pass`
any case-mix (so TBs that emit uppercase verdicts no longer fall through to not_run/unknown),
that the FAIL marker still wins over the PASS marker (crash precedence preserved), and that the
_completion() crash-marker check is untouched (still fail-closes on a Segmentation fault even
when a VERDICT=PASS marker is present).

Non-vacuity: M1_mutation_revert_IGNORECASE proves the IGNORECASE flag is load-bearing by
stripping it from the BB_TEST_END regexes in a mutated copy of the source and asserting N2/N3
now regress to not_run. M2_completion_unchanged proves the fix did not touch _completion().

Run: $BB_CAD_PYTHON .claude/tests/test_parse_verilator_case_insensitive.py
Exit 0 = every check behaved as expected; non-zero = a check regressed.
"""
from __future__ import annotations

import importlib.util
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PARSE_VERILATOR = ROOT / ".claude" / "scripts" / "verification" / "parse_verilator.py"

FAILS: list[str] = []


def _expect(check_name: str, got, expected) -> None:
    ok = got == expected
    status = "[PASS]" if ok else "[FAIL]"
    line = f"{status} {check_name}: got={got!r} expected={expected!r}"
    print(line)
    if not ok:
        FAILS.append(check_name)


def _load_module():
    spec = importlib.util.spec_from_file_location("parse_verilator", str(PARSE_VERILATOR))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    if not PARSE_VERILATOR.is_file():
        print(f"[FAIL] missing source: {PARSE_VERILATOR}")
        return 1
    mod = _load_module()

    # N1_lowercase: lowercase verdict=pass -> "pass"
    v, _ = mod._verdict("foo\nBB_TEST_END verdict=pass errors=0\nbar\n")
    _expect("N1_lowercase", v, "pass")

    # N2_uppercase: VERDICT=PASS -> "pass"
    v, _ = mod._verdict("BB_TEST_END VERDICT=PASS errors=0 sim_time_fs=1000\n")
    _expect("N2_uppercase", v, "pass")

    # N3_mixedcase: Verdict=Pass -> "pass"
    v, _ = mod._verdict("BB_TEST_END Verdict=Pass errors=0\n")
    _expect("N3_mixedcase", v, "pass")

    # N4_missing_marker: no BB_TEST_END line at all -> "not_run"
    v, _ = mod._verdict("only build noise, no end marker\nVERILATOR_RUN_COMPLETE\n")
    _expect("N4_missing_marker", v, "not_run")

    # N5_malformed: BB_TEST_END present but no verdict= token -> "not_run"
    v, _ = mod._verdict("BB_TEST_END garbage no verdict token\n")
    _expect("N5_malformed", v, "not_run")

    # N6_conflict_fail_wins: BOTH verdict=pass AND VERDICT=FAIL -> "fail"
    v, _ = mod._verdict(
        "BB_TEST_END verdict=pass errors=0\n"
        "BB_TEST_END VERDICT=FAIL errors=1\n"
    )
    _expect("N6_conflict_fail_wins", v, "fail")

    # N7_conflict_pass_after_fail: FAIL first then pass -> "fail" (FAIL wins regardless of order)
    v, _ = mod._verdict(
        "BB_TEST_END VERDICT=FAIL errors=1\n"
        "BB_TEST_END verdict=pass errors=0\n"
    )
    _expect("N7_conflict_pass_after_fail", v, "fail")

    # N8_FAIL_marker_only: VERDICT=FAIL only -> "fail"
    v, _ = mod._verdict("BB_TEST_END VERDICT=FAIL errors=1\n")
    _expect("N8_FAIL_marker_only", v, "fail")

    # M1_mutation_revert_IGNORECASE: strip re.IGNORECASE from the BB_TEST_END verdict regexes
    # in a mutated copy of the source; N2_uppercase and N3_mixedcase MUST now regress to not_run.
    original = PARSE_VERILATOR.read_text()
    # Precise replace: ONLY the two BB_TEST_END verdict regexes. The needle includes the full
    # BB_TEST_END[^\n]*\bverdict=... pattern prefix so the TEST\s*FAIL/TEST\s*PASS fallbacks
    # (which share the trailing ", sim_log_text, re.IGNORECASE)" suffix) are NOT touched, and
    # the SUMM_FRAC_RE/SUMM_PCT_RE module-level compile() calls (re.IGNORECASE | re.MULTILINE)
    # are NOT touched.
    fail_needle = r're.search(r"BB_TEST_END[^\n]*\bverdict=fail\b", sim_log_text, re.IGNORECASE)'
    fail_repl = r're.search(r"BB_TEST_END[^\n]*\bverdict=fail\b", sim_log_text)'
    pass_needle = r're.search(r"BB_TEST_END[^\n]*\bverdict=pass\b", sim_log_text, re.IGNORECASE)'
    pass_repl = r're.search(r"BB_TEST_END[^\n]*\bverdict=pass\b", sim_log_text)'
    fail_hits = original.count(fail_needle)
    pass_hits = original.count(pass_needle)
    if fail_hits != 1 or pass_hits != 1:
        print(f"[FAIL] M1_mutation_revert_IGNORECASE: expected exactly 1 fail + 1 pass "
              f"BB_TEST_END verdict regex, found fail={fail_hits} pass={pass_hits} "
              "(mutation refused to avoid breaking unrelated regexes)")
        FAILS.append("M1_mutation_revert_IGNORECASE_needle_count")
        mutated = None
    else:
        mutated = original.replace(fail_needle, fail_repl).replace(pass_needle, pass_repl)
        mut_ns: dict = {"__name__": "parse_verilator_mutated", "__file__": "<mutated>"}
        try:
            exec(compile(mutated, "<mutated>", "exec"), mut_ns)
        except Exception as exc:  # noqa: BLE001
            print(f"[FAIL] M1_mutation_revert_IGNORECASE: mutated source failed to exec: {exc!r}")
            FAILS.append("M1_mutation_revert_IGNORECASE_exec")
            mut_ns = None
        if mut_ns is not None:
            mut_verdict = mut_ns["_verdict"]
            # N2_uppercase regress -> not_run under the mutated (case-sensitive) copy
            v2, _ = mut_verdict("BB_TEST_END VERDICT=PASS errors=0\n")
            _expect("M1_mutation_revert_IGNORECASE_N2_regresses", v2, "not_run")
            # N3_mixedcase regress -> not_run under the mutated copy
            v3, _ = mut_verdict("BB_TEST_END Verdict=Pass errors=0\n")
            _expect("M1_mutation_revert_IGNORECASE_N3_regresses", v3, "not_run")
            # Sanity: lowercase still matches even under the mutated copy (case-sensitive still
            # accepts lowercase) — proves the mutation is surgical, not a total disablement.
            v1, _ = mut_verdict("BB_TEST_END verdict=pass errors=0\n")
            _expect("M1_mutation_revert_IGNORECASE_N1_still_matches", v1, "pass")

    # M2_completion_unchanged: a Segmentation fault in the log must keep completed=False even
    # when a BB_TEST_END VERDICT=PASS marker is present (rc=0 + crash marker -> not completed).
    log_with_crash = (
        "VERILATOR_RUN_COMPLETE\n"
        "BB_TEST_END VERDICT=PASS errors=0\n"
        "Segmentation fault\n"
        "exit:0\n"
    )
    completed, comp_err = mod._completion(log_with_crash, sim_rc=0)
    _expect("M2_completion_unchanged_completed", completed, False)
    _expect("M2_completion_unchanged_error", comp_err, "VERILATOR_SIM_CRASH")

    # Sanity: crash-precedence propagation through parse_verilator is unchanged — a clean log
    # with a positive verdict still yields completed=True (proves we didn't invert _completion).
    log_clean = (
        "VERILATOR_RUN_COMPLETE\n"
        "BB_TEST_END VERDICT=PASS errors=0\n"
    )
    completed_clean, comp_err_clean = mod._completion(log_clean, sim_rc=0)
    _expect("M2_completion_clean_accepted", completed_clean, True)
    _expect("M2_completion_clean_error", comp_err_clean, None)

    print()
    if FAILS:
        print(f"[FAIL] {len(FAILS)} check(s) failed: {', '.join(FAILS)}")
        return 1
    print("[PASS] all checks behaved as expected")
    return 0


if __name__ == "__main__":
    sys.exit(main())
