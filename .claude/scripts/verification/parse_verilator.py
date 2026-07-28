#!/home/s8/Babel/.venv/bin/python
"""parse_verilator.py — parse one Verilator run (the IMC-free REAL coverage backend, 5.050 +
verilator_coverage) into the dynamic-evidence shape.

FALSE-GREEN PREVENTED (§4.5): the old rendered shell ended on `echo`, so a run that printed
`Coverage: 100.0 %`, `TEST PASS`, then `Segmentation fault` / `exit:139` still exited the
shell with 0 and parsed as valid=true, meets_target=true. This parser makes `valid` require
CLEAN COMPLETION (rc==0 + VERILATOR_RUN_COMPLETE, no crash marker) AND a positive test
verdict — a high coverage % from a crashed run can NEVER mint validity. Mirrors the Phase-A
bb-invoke-verilator/scripts/parse_verilator.py strictness.

Coverage (§5.9): line/branch/toggle carry {numerator, denominator, backend="verilator",
scope}; a bare percentage is never emitted, and an unmeasurable metric stays null.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# verilator_coverage summary rows. Prefer the fraction form "( 6/ 6)" for numerator/denominator.
SUMM_FRAC_RE = re.compile(
    r"^\s*(?P<metric>line|branch|toggle|expr|fsm_state|fsm_arc|user|functional)\s*:\s*"
    r"(?P<pct>\d+(?:\.\d+)?)\s*%\s*\(\s*(?P<num>\d+)\s*/\s*(?P<den>\d+)\s*\)",
    re.IGNORECASE | re.MULTILINE)
SUMM_PCT_RE = re.compile(
    r"^\s*(?P<metric>line|branch|toggle|expr|fsm_state|fsm_arc|user|functional)\s*:\s*"
    r"(?P<pct>\d+(?:\.\d+)?)\s*%",
    re.IGNORECASE | re.MULTILINE)


def _coverage_metric(text: str, metric: str, scope: str) -> dict:
    """{numerator, denominator, pct, backend, scope}. Fraction form gives a real denominator;
    percentage-only leaves denominator null so it can't be merged as if scoped (§5.9)."""
    num = den = pct = None
    for m in SUMM_FRAC_RE.finditer(text):
        if m.group("metric").lower() == metric.lower():
            num, den, pct = int(m.group("num")), int(m.group("den")), float(m.group("pct"))
            break
    if pct is None:
        for m in SUMM_PCT_RE.finditer(text):
            if m.group("metric").lower() == metric.lower():
                pct = float(m.group("pct"))
                break
    return {"metric": metric, "numerator": num, "denominator": den,
            "pct": pct, "backend": "verilator", "scope": scope}


def _completion(sim_log_text: str, sim_rc: int | None) -> tuple[bool, str | None]:
    """A verilator run is trustworthy only if rc==0 AND the log shows completion with no crash
    marker (§4.5). rc wins over any coverage %/marker."""
    if sim_rc is not None and sim_rc != 0:
        return False, f"VERILATOR_SIM_EXIT_{sim_rc}"
    if re.search(r"VERILATOR_BUILD_FAILED", sim_log_text):
        return False, "VERILATOR_BUILD_FAILED"
    if re.search(r"%Error|Assertion failed|Aborted|Segmentation fault|core dumped",
                 sim_log_text, re.IGNORECASE):
        return False, "VERILATOR_SIM_CRASH"
    if not re.search(r"VERILATOR_RUN_COMPLETE", sim_log_text):
        return False, "VERILATOR_NO_COMPLETION"
    return True, None


def _verdict(sim_log_text: str) -> tuple[str, str | None]:
    """Positive test verdict: a FAIL marker wins over a PASS marker (crash precedence).

    Case-insensitive on the BB_TEST_END verdict tokens: TBs emit `VERDICT=PASS`, `Verdict=Pass`,
    `verdict=PASS`, etc. (VB-08). Without IGNORECASE these fall through to not_run/unknown. The
    word boundary `\\b` still anchors the token end after `=`. Crash precedence (FAIL wins over
    PASS) is preserved by the early-return order."""
    if re.search(r"BB_TEST_END[^\n]*\bverdict=fail\b", sim_log_text, re.IGNORECASE) or \
            re.search(r"TEST\s*FAIL", sim_log_text, re.IGNORECASE):
        return "fail", "TEST_FAIL_MARKER"
    if re.search(r"BB_TEST_END[^\n]*\bverdict=pass\b", sim_log_text, re.IGNORECASE) or \
            re.search(r"TEST\s*PASS", sim_log_text, re.IGNORECASE):
        return "pass", None
    return "not_run", "NO_POSITIVE_TEST_VERDICT"


def parse_verilator(summary_path: Path, sim_log_path: Path, sim_rc: int | None,
                    cov_scope: str) -> dict:
    summary_text = summary_path.read_text(errors="replace") if summary_path.is_file() else ""
    sim_text = sim_log_path.read_text(errors="replace") if sim_log_path.is_file() else ""

    # Recover rc from trailing exit:<rc> if not passed (the LAST one — the sim, not an echo).
    if sim_rc is None and sim_text:
        found = re.findall(r"exit:(\d+)", sim_text)
        if found:
            sim_rc = int(found[-1])

    completed, comp_error = _completion(sim_text, sim_rc)
    verdict, verdict_error = _verdict(sim_text)

    metrics = {m: _coverage_metric(summary_text, m, cov_scope)
               for m in ("line", "branch", "toggle")}
    have_metrics = all(metrics[m]["pct"] is not None for m in ("line", "branch", "toggle"))

    # valid ⇒ completed cleanly AND positive verdict AND metrics present. Coverage % alone,
    # even 100%, can NOT lift a crashed/incomplete run (§4.5).
    if not completed:
        error, valid, test_verdict = comp_error, False, "fail"
    elif verdict == "fail":
        error, valid, test_verdict = verdict_error, False, "fail"
    elif verdict == "not_run":
        error, valid, test_verdict = verdict_error, False, "unknown"
    elif not have_metrics:
        missing = [m for m in ("line", "branch", "toggle") if metrics[m]["pct"] is None]
        error, valid, test_verdict = f"MISSING_METRICS:{missing}", False, "unknown"
    else:
        error, valid, test_verdict = None, True, "pass"

    return {
        "valid": valid,
        "error": error,
        "backend": "verilator",
        "test_verdict": test_verdict,
        "process_return_code": sim_rc,
        "completed": completed,
        "verdict_markers": {
            "positive_verdict": verdict == "pass",
            "run_complete": bool(re.search(r"VERILATOR_RUN_COMPLETE", sim_text)),
            "crash_marker": comp_error == "VERILATOR_SIM_CRASH",
        },
        "coverage": {"backend": "verilator", "scope": cov_scope, "metrics": metrics},
        "log_path": str(sim_log_path),
        "summary_path": str(summary_path),
    }


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Parse a Verilator run (IMC-free real coverage backend); valid requires "
                    "clean completion (rc==0 + RUN_COMPLETE, no crash) AND a positive verdict.")
    ap.add_argument("--summary", required=True, help="verilator_coverage summary report")
    ap.add_argument("--sim-log", required=True, help="sim log (build+run, with trailing exit:<rc>)")
    ap.add_argument("--out", required=True, help="dynamic-evidence JSON output path")
    ap.add_argument("--sim-rc", type=int, default=None,
                    help="real sim process rc from job_runner (authoritative; a non-zero rc fail-closes)")
    ap.add_argument("--cov-scope", default="unspecified", help="coverage scope/hierarchy tag (§5.9)")
    args = ap.parse_args()

    result = parse_verilator(Path(args.summary), Path(args.sim_log), args.sim_rc, args.cov_scope)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
