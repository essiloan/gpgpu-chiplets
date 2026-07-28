#!/home/s8/Babel/.venv/bin/python
"""parse_sim_log.py — Phase 3: extract sim result from the xrun log.

Regexes over xrun_<stamp>.log → sim_summary_<stamp>.json. Finalizes `valid`:
exit 0 AND no `xmvlog: *E` / `xmsim: *E` compile/elab errors AND no `Assertion failed`.

Xcelium message conventions probed:
  - `$finish` line variants:  `$finish at simulation time 1500`, `at time 1500 NS + 0`,
    `Simulation complete via $finish at time ...`.
  - Errors:                   `xmvlog: *E,<code>:`, `xmsim: *E,<code>:`, `xrun: *E,`.
  - Assertions:               `Assertion failed.`, `Fatal: (vsim-XXXX)`.
  - Test verdict:             `TEST PASS` / `TEST FAIL` / `Test passed: N`.
"""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path


def grab(pattern: str, text: str, cast=float, default=None):
    m = re.search(pattern, text)
    return cast(m.group(1)) if m else default


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--cov-work", default=None, help="cov_work dir (default <out_dir>/cov_work)")
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    log_path = Path(args.log)
    log = log_path.read_text(errors="replace") if log_path.is_file() else ""

    # ── 1. simulation time from $finish ──
    sim_time_ns = (
        grab(r"\$finish[^\n]*?\btime[^\n]*?(\d+(?:\.\d+)?)", log, float)
        or grab(r"at\s+(?:simulation\s+)?time\s*[=:]\s*(\d+(?:\.\d+)?)", log, float)
        or grab(r"\$finish\s+at\s+(\d+(?:\.\d+)?)", log, float)
    )

    # ── 2. Xcelium errors (xmvlog/xmsim/xrun *E/*SE = error, *F = fatal; *W = warning, ignored) ──
    # `*SE,` is severity-error (e.g. `xrun: *SE,BDOPT: Unknown option -foo.` from an invalid
    # xrun flag — the dominant failure mode when a renderer emits a VCS/Verdi-style flag).
    # `*E,` is the classic compile/elab error; `*F,` is a fatal (e.g. license/scratch abort).
    err_lines = re.findall(r"(?:xmvlog|xmsim|xrun|irun|xmelab):\s*\*(?:SE|[EF]),[^\n]*", log)
    # Fatal elab/sim errors also count (may appear without a tool prefix)
    err_lines += re.findall(r"\*F,[^\n]*", log)
    has_compile_errors = len(err_lines) > 0

    # ── 3. assertions ──
    assertion_failures = re.findall(r"Assertion failed[^\n]*", log)
    assertions_pass = (not has_compile_errors) and (len(assertion_failures) == 0)

    # ── 4. test verdict markers ──
    # Structured verdict contract (verification refactor §11.3): a trustworthy PASS needs a
    # POSITIVE verdict marker, not merely the absence of errors. We accept either the new
    # BB_TEST_END verdict protocol or the legacy `TEST PASS` marker.
    pass_markers = len(re.findall(r"\bTEST\s+PASS\b", log, re.IGNORECASE))
    fail_markers = len(re.findall(r"\bTEST\s+FAIL\b", log, re.IGNORECASE))
    bb_end_pass = len(re.findall(r"BB_TEST_END[^\n]*\bverdict=pass\b", log))
    bb_end_fail = len(re.findall(r"BB_TEST_END[^\n]*\bverdict=fail\b", log))
    pass_markers += bb_end_pass
    fail_markers += bb_end_fail
    if fail_markers > 0:
        assertions_pass = False

    # ── 4b. completion evidence ──
    # A run must demonstrably COMPLETE ($finish / explicit run-complete marker). An abrupt
    # stop with exit:0 but no completion is NOT a pass (NEG-002/003).
    completed = bool(
        sim_time_ns is not None
        or re.search(r"\$finish", log)
        or re.search(r"Simulation complete", log, re.IGNORECASE)
        or re.search(r"XCELIUM_RUN_COMPLETE", log)
    )
    # Positive verdict = at least one pass marker AND zero fail markers.
    has_positive_verdict = (pass_markers > 0) and (fail_markers == 0)

    # ── 5. exit code ──
    exit_code = grab(r"exit:(\d+)", log, int, default=-1)

    # ── 6. error classification ──
    error = None
    if "VERSION_MISMATCH" in log:
        error = "VERSION_MISMATCH"
    elif "exit:124" in log or "TIMEOUT" in log:
        error = "XCELIUM_TIMEOUT"
    elif re.search(r"license", log, re.IGNORECASE) and re.search(r"denied|checkout", log, re.IGNORECASE):
        error = "LICENSE"
    elif exit_code != 0:
        error = (err_lines[0][:200] if err_lines
                 else f"XCELIUM_EXIT_{exit_code}")
    elif not completed:
        # exit:0 but the sim never reached $finish / completion — the classic masked-crash
        # or early-abort false-green.
        error = "NO_COMPLETION"
    elif not has_positive_verdict:
        # Ran to completion but emitted no positive test verdict — a smoke skeleton, not a
        # verified pass. Kept distinct so a caller can tell "smoke ran" from "test passed".
        error = "NO_TEST_VERDICT"

    # `valid` now means: the run completed AND produced a trustworthy positive verdict with
    # no errors/assertions. Absence-of-error alone can no longer mint a pass.
    valid = (
        exit_code == 0
        and assertions_pass
        and completed
        and has_positive_verdict
        and (error is None)
    )

    cov_dir = args.cov_work or str(out_dir / "cov_work")
    vcd_path = out_dir / f"{args.stamp}.vcd"

    result = {
        "valid": valid,
        "error": error,
        "assertions_pass": assertions_pass,
        "sim_time_ns": sim_time_ns,
        "exit_code": exit_code,
        "log_path": str(log_path),
        "vcd_path": str(vcd_path) if vcd_path.is_file() else None,
        "cov_dir": cov_dir if Path(cov_dir).is_dir() else None,
        "script_path": str(out_dir / f"run_xcelium_{args.stamp}.sh"),
        "details": {
            "error_count": len(err_lines),
            "assertion_failures": len(assertion_failures),
            "pass_markers": pass_markers,
            "fail_markers": fail_markers,
            "errors": [e[:200] for e in err_lines[:10]],
            "failed_assertions": [a[:200] for a in assertion_failures[:10]],
        },
        "stamp": args.stamp,
    }
    out = out_dir / f"sim_summary_{args.stamp}.json"
    out.write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
