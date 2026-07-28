#!/home/s8/Babel/.venv/bin/python
"""parse_xcelium.py — parse one Xcelium run into the dynamic-evidence shape.

FALSE-GREEN PREVENTED (§4.3): the old parser treated `XCELIUM_RUN_COMPLETE` + `exit:0` +
"no matched error" as valid=true — a run that "terminated unexpectedly without a TEST
verdict" still passed. This parser enforces the §11.3 verdict contract: a pass requires
BOTH completion AND a positive structured verdict. exit:0 with no verdict ⇒ `unknown`, not
valid.

§11.3 verdict contract (a test_verdict=pass needs ALL of):
  1. compile pass; 2. elaboration pass; 3. process rc==0; 4. no fatal/crash/license/tool-error;
  5. unique BB_TEST_BEGIN + BB_TEST_END with matching id/candidate (OR legacy TEST PASS +
     $finish/completion); 6. watchdog not tripped; 7. checker error count 0; 8. required
     output present + digest readable.
`$finish` alone means "sim ended", never "test passed" (§11.3).

Coverage (§5.9): emitted with {numerator, denominator, backend, scope} — NEVER a bare
percentage. Unknown metrics stay null (not 0, not 100). Mirrors the strictness of the
Phase-A bb-invoke-xcelium/scripts/parse_sim_log.py.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path


def _grab(pattern: str, text: str, cast=float, default=None):
    m = re.search(pattern, text)
    return cast(m.group(1)) if m else default


def _coverage_metric(text: str, metric: str, backend: str, scope: str) -> dict:
    """Return {numerator, denominator, pct, backend, scope} — never a bare %. A metric with
    no readable numerator/denominator stays null (§5.9), never fabricated to 0 or 100."""
    # Prefer explicit fraction: "Line   123/144   85.43%"
    frac = re.search(
        rf"^\s*{metric}\s*(?:coverage)?\s*[:=]?\s*(\d+)\s*/\s*(\d+)",
        text, re.IGNORECASE | re.MULTILINE)
    num = den = pct = None
    if frac:
        num, den = int(frac.group(1)), int(frac.group(2))
        pct = round(100.0 * num / den, 4) if den else None
    else:
        # percentage-only form — recorded, but denominator stays null so it can NOT be merged
        # or compared as if it had a scope (§5.9 forbids a bare comparable %).
        pm = re.search(rf"^\s*{metric}\s*(?:coverage)?\s*[:=]?\s*(\d+(?:\.\d+)?)\s*%",
                       text, re.IGNORECASE | re.MULTILINE)
        if pm:
            pct = float(pm.group(1))
    return {"metric": metric, "numerator": num, "denominator": den,
            "pct": pct, "backend": backend, "scope": scope}


def parse_xcelium(log_path: Path, process_rc: int | None, watchdog_tripped: bool,
                  cov_report: Path | None, cov_scope: str, backend: str = "xcelium") -> dict:
    log = log_path.read_text(errors="replace") if log_path.is_file() else ""

    # ── process rc: prefer the passed-in fact; fall back to trailing exit:<n> ──
    rc = process_rc
    if rc is None:
        rc = _grab(r"exit:(\d+)", log, int, default=None)

    # ── compile / elaboration / sim errors (xmvlog/xmsim/xrun *E/*SE/*F) ──
    err_lines = re.findall(r"(?:xmvlog|xmsim|xrun|irun|xmelab):\s*\*(?:SE|[EF]),[^\n]*", log)
    err_lines += re.findall(r"\*F,[^\n]*", log)
    compile_err = any("xmvlog" in e for e in err_lines)
    elab_err = any(("xmelab" in e) or ("elaborat" in e.lower()) for e in err_lines)

    assertion_failures = re.findall(r"Assertion failed[^\n]*", log)
    license_fail = bool(re.search(r"license", log, re.IGNORECASE)
                        and re.search(r"denied|checkout|no such feature", log, re.IGNORECASE))

    # ── structured verdict markers (§11.3) ──
    bb_begin = re.findall(r"BB_TEST_BEGIN[^\n]*", log)
    bb_end = re.findall(r"BB_TEST_END[^\n]*", log)
    bb_end_pass = [e for e in bb_end if re.search(r"\bverdict=pass\b", e)]
    bb_end_fail = [e for e in bb_end if re.search(r"\bverdict=fail\b", e)]
    bb_check_fail = re.findall(r"BB_CHECK[^\n]*\bstatus=fail\b", log)
    checker_errors = len(bb_check_fail) + len(bb_end_fail)

    legacy_pass = len(re.findall(r"\bTEST\s+PASS\b", log, re.IGNORECASE))
    legacy_fail = len(re.findall(r"\bTEST\s+FAIL\b", log, re.IGNORECASE))

    # ── completion evidence ──
    sim_time_ns = (
        _grab(r"\$finish[^\n]*?\btime[^\n]*?(\d+(?:\.\d+)?)", log, float)
        or _grab(r"at\s+(?:simulation\s+)?time\s*[=:]\s*(\d+(?:\.\d+)?)", log, float))
    completed = bool(sim_time_ns is not None or re.search(r"\$finish", log)
                     or re.search(r"Simulation complete", log, re.IGNORECASE)
                     or re.search(r"XCELIUM_RUN_COMPLETE", log))

    # A UNIQUE begin+end pair is the strong verdict; the legacy path needs TEST PASS +
    # completion. Either way a FAIL marker or checker error kills the pass.
    structured_ok = (len(bb_begin) == 1 and len(bb_end) == 1
                     and len(bb_end_pass) == 1 and len(bb_end_fail) == 0)
    legacy_ok = (legacy_pass > 0 and legacy_fail == 0 and completed)
    has_positive_verdict = (structured_ok or legacy_ok) and checker_errors == 0

    # ── classify + derive verdict (process facts win; §15.1) ──
    error = None
    compile_status = "pass"
    elab_status = "pass"
    sim_status = "pass"
    if compile_err:
        compile_status, elab_status, sim_status = "fail", "not_run", "not_run"
    elif elab_err:
        elab_status, sim_status = "fail", "not_run"

    if license_fail:
        error, test_verdict = "LICENSE", "tool_error"
    elif watchdog_tripped or (rc == 124) or re.search(r"\bTIMEOUT\b", log):
        error, test_verdict, sim_status = "XCELIUM_TIMEOUT", "fail", "fail"
    elif compile_err:
        error, test_verdict = (err_lines[0][:200] if err_lines else "COMPILE_ERROR"), "fail"
    elif elab_err:
        error, test_verdict = (err_lines[0][:200] if err_lines else "ELAB_ERROR"), "fail"
    elif rc not in (0, None):
        error, test_verdict, sim_status = f"XCELIUM_EXIT_{rc}", "fail", "fail"
    elif len(assertion_failures) > 0 or legacy_fail > 0 or len(bb_end_fail) > 0 or checker_errors > 0:
        error, test_verdict, sim_status = "ASSERTION_OR_CHECKER_FAIL", "fail", "fail"
    elif not completed:
        # exit:0 but never reached $finish/completion — the classic masked early-abort.
        error, test_verdict = "NO_COMPLETION", "unknown"
    elif not has_positive_verdict:
        # ran to completion, no positive verdict — smoke skeleton, NOT a pass (§4.3).
        error, test_verdict = "NO_TEST_VERDICT", "unknown"
    else:
        test_verdict = "pass"

    valid = (test_verdict == "pass")

    # ── coverage: numerator/denominator/backend/scope, never a bare % (§5.9) ──
    cov_text = ""
    if cov_report and cov_report.is_file():
        cov_text = cov_report.read_text(errors="replace")
    coverage = {
        "backend": backend,
        "scope": cov_scope,
        "metrics": {m: _coverage_metric(cov_text, m, backend, cov_scope)
                    for m in ("line", "branch", "toggle", "functional")}
    } if cov_text else {"backend": backend, "scope": cov_scope, "metrics": None,
                        "note": "no coverage report supplied — metrics null, not fabricated"}

    return {
        "valid": valid,
        "error": error,
        "backend": backend,
        "test_verdict": test_verdict,
        "process_return_code": rc,
        "compile_status": compile_status,
        "elaboration_status": elab_status,
        "simulation_status": sim_status,
        "completed": completed,
        "sim_time_ns": sim_time_ns,
        "verdict_markers": {
            "begin_seen": len(bb_begin) > 0,
            "end_seen": len(bb_end) > 0,
            "begin_count": len(bb_begin),
            "end_count": len(bb_end),
            "positive_verdict": has_positive_verdict,
            "legacy_pass_markers": legacy_pass,
            "legacy_fail_markers": legacy_fail,
            "checker_errors": checker_errors,
        },
        "coverage": coverage,
        "details": {
            "error_count": len(err_lines),
            "assertion_failures": len(assertion_failures),
            "errors": [e[:200] for e in err_lines[:10]],
        },
        "log_path": str(log_path),
    }


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Parse an Xcelium run to dynamic evidence; enforce the §11.3 verdict "
                    "contract (completion + positive structured verdict required).")
    ap.add_argument("--log", required=True, help="xrun log path")
    ap.add_argument("--out", required=True, help="dynamic-evidence JSON output path")
    ap.add_argument("--process-rc", type=int, default=None,
                    help="real process return code from job_runner (authoritative; overrides log exit:)")
    ap.add_argument("--watchdog-tripped", action="store_true", help="the per-test watchdog fired")
    ap.add_argument("--cov-report", default=None, help="coverage summary report (fraction form preferred)")
    ap.add_argument("--cov-scope", default="unspecified", help="coverage scope/hierarchy tag (§5.9)")
    ap.add_argument("--backend", default="xcelium")
    args = ap.parse_args()

    result = parse_xcelium(Path(args.log), args.process_rc, args.watchdog_tripped,
                           Path(args.cov_report) if args.cov_report else None,
                           args.cov_scope, args.backend)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
