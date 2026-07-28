#!/home/s8/Babel/.venv/bin/python
"""parse_verilator.py — Phase 3: parse verilator_coverage summary → test_report.json.

verilator_coverage prints a clean text summary (line/branch/toggle/expr/fsm %), which maps
directly to the test_report schema. This is the IMC-free coverage path: real line/branch/
toggle numbers without IMC, licensed Xcelium, or a UCIS parser.

Output contract is identical to bb-collect-coverage/parse_cov.py (nested code_coverage,
status enum pass/fail/skip matching test_report.schema.json + the test gate), so the
verification gate and bba-guru-verification treat it as a drop-in.

Fail-closed: missing summary metrics → valid=false, never 100%.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

# verilator_coverage summary row, e.g.:  "  line      : 100.0% ( 6/ 6)"
SUMM_RE = re.compile(
    r"^\s*(?P<metric>line|branch|toggle|expr|fsm_state|fsm_arc|user|functional)\s*:\s*"
    r"(?P<pct>\d+(?:\.\d+)?)\s*%",
    re.IGNORECASE | re.MULTILINE,
)
# Functional coverage from the C++ TB's printf("Coverage: NN %%")
SIM_COV_RE = re.compile(r"Coverage:\s*(\d+(?:\.\d+)?)\s*%", re.IGNORECASE)


def _grab(summary_text: str, metric: str) -> float | None:
    for m in SUMM_RE.finditer(summary_text):
        if m.group("metric").lower() == metric.lower():
            return float(m.group("pct"))
    return None


def _sha256(path: str) -> str:
    if not path or not Path(path).is_file():
        return ""
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _tests_from_simlog(sim_log: str) -> list[dict]:
    """Extract per-test pass/fail (status enum matches schema + gate).

    ⚠️ NO FABRICATION (verification refactor §15.5 / NEG-005): absent log, or a log with no
    positive verdict marker, yields `not_run` — NOT a synthetic pass. A `fail` marker wins
    over a `pass` marker (crash precedence)."""
    if not sim_log or not Path(sim_log).is_file():
        return [{"name": "regression", "status": "not_run", "log": sim_log or "",
                 "reason": "sim log absent"}]
    text = Path(sim_log).read_text(errors="replace")
    if re.search(r"TEST\s*FAIL", text, re.IGNORECASE):
        return [{"name": "regression", "status": "fail", "log": sim_log}]
    if re.search(r"TEST\s*PASS", text, re.IGNORECASE):
        return [{"name": "regression", "status": "pass", "log": sim_log}]
    return [{"name": "regression", "status": "not_run", "log": sim_log,
             "reason": "no TEST PASS/FAIL verdict marker"}]


def _sim_completed_ok(sim_log: str, sim_rc: int | None) -> tuple[bool, str | None]:
    """A verilator run is trustworthy only if the sim process returned 0 AND the log shows
    completion with no crash marker. Returns (ok, error). sim_rc=None (caller did not pass
    the rc) degrades gracefully to log-only evidence."""
    text = Path(sim_log).read_text(errors="replace") if sim_log and Path(sim_log).is_file() else ""
    if sim_rc is not None and sim_rc != 0:
        return False, f"VERILATOR_SIM_EXIT_{sim_rc}"
    if re.search(r"VERILATOR_BUILD_FAILED", text):
        return False, "VERILATOR_BUILD_FAILED"
    if re.search(r"VERILATOR_NO_COVERAGE_DAT", text):
        return False, "VERILATOR_NO_COVERAGE_DAT"
    # crash / assertion-abort markers Verilated C++ emits
    if re.search(r"%Error|Assertion failed|Aborted|Segmentation fault|core dumped", text, re.IGNORECASE):
        return False, "VERILATOR_SIM_CRASH"
    if not re.search(r"VERILATOR_RUN_COMPLETE", text):
        return False, "VERILATOR_NO_COMPLETION"
    return True, None


def parse_verilator(summary_path: str, sim_log: str, design_name: str, stamp: str,
                    rtl_artifact: str, target_pct: float,
                    branch_floor: float, toggle_floor: float,
                    iteration_count: int, sim_rc: int | None = None) -> dict:
    summary_text = Path(summary_path).read_text(errors="replace") if Path(summary_path).is_file() else ""

    # ── completion evidence FIRST (verification refactor §15.5 / NEG-005/006) ──
    # A crashed / non-completing sim can still leave a partial coverage.dat that parses to
    # high percentages. Coverage numbers are only trustworthy once the sim demonstrably
    # completed with rc==0 and no crash marker — check that before minting valid=True.
    completed, sim_error = _sim_completed_ok(sim_log, sim_rc)

    line_cov = _grab(summary_text, "line")
    branch_cov = _grab(summary_text, "branch")
    toggle_cov = _grab(summary_text, "toggle")

    # functional: prefer TB's $display/printf; fall back to a 'functional'/'user' summary row.
    func_cov = _grab(summary_text, "functional") or _grab(summary_text, "user")
    if func_cov is None and sim_log and Path(sim_log).is_file():
        sims = [float(m.group(1)) for m in SIM_COV_RE.finditer(Path(sim_log).read_text(errors="replace"))]
        if sims:
            func_cov = max(sims)

    if func_cov is None or line_cov is None or branch_cov is None or toggle_cov is None:
        missing = [k for k, v in [("line", line_cov), ("branch", branch_cov),
                                  ("toggle", toggle_cov), ("functional", func_cov)] if v is None]
        return {
            "valid": False,
            "error": f"verilator_coverage summary missing metrics: {missing} "
                     f"(cov_summary present={bool(summary_text.strip())})",
            "design_name": design_name, "stamp": stamp,
        }

    tests = _tests_from_simlog(sim_log)
    tests_pass = len(tests) > 0 and all(t.get("status") == "pass" for t in tests)

    if not completed:
        # Sim did not complete/crashed — coverage numbers are NOT trustworthy. fail-closed,
        # but surface the parsed numbers for diagnosis (meets_target forced False).
        return {
            "valid": False,
            "error": sim_error or "VERILATOR_SIM_INCOMPLETE",
            "design_name": design_name, "stamp": stamp,
            "sim_engine": "verilator",
            "code_coverage": {"line": round(line_cov, 2), "branch": round(branch_cov, 2),
                              "toggle": round(toggle_cov, 2)},
            "functional_coverage": round(func_cov, 2),
            "meets_target": False,
            "tests": tests,
        }

    meets_target = (func_cov >= target_pct and line_cov >= target_pct
                    and branch_cov >= branch_floor and toggle_cov >= toggle_floor)

    inputs = [
        {"path": sim_log or "", "sha256": _sha256(sim_log)},
        {"path": rtl_artifact or "", "sha256": _sha256(rtl_artifact)},
    ]

    return {
        "design_name": design_name,
        "stamp": stamp,
        # valid means: metrics present AND sim completed cleanly AND a positive test verdict.
        # Coverage percentages alone can no longer mint validity (NEG-005/006).
        "valid": tests_pass,
        "error": None if tests_pass else "NO_POSITIVE_TEST_VERDICT",
        "sim_engine": "verilator",
        "functional_coverage": round(func_cov, 2),
        "code_coverage": {
            "line": round(line_cov, 2),
            "branch": round(branch_cov, 2),
            "toggle": round(toggle_cov, 2),
        },
        # expr/fsm are Verilator extras (not in the gate) — surfaced for visibility.
        "verilator_extras": {
            k: v for k, v in (("expr", _grab(summary_text, "expr")),
                              ("fsm_state", _grab(summary_text, "fsm_state")),
                              ("fsm_arc", _grab(summary_text, "fsm_arc"))) if v is not None
        },
        "meets_target": meets_target,
        "target_pct": target_pct,
        "branch_floor": branch_floor,
        "toggle_floor": toggle_floor,
        "tests": tests,
        "inputs": inputs,
        "iteration_count": iteration_count,
        "reports": {"summary": summary_path},
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--summary", required=True, help="cov_summary_<stamp>.rpt (verilator_coverage output)")
    ap.add_argument("--sim-log", required=True)
    ap.add_argument("--out", required=True, help="test_report.json path")
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--rtl-artifact", default=None)
    ap.add_argument("--target-pct", type=float, default=100.0)
    ap.add_argument("--branch-floor", type=float, default=95.0)
    ap.add_argument("--toggle-floor", type=float, default=90.0)
    ap.add_argument("--iteration-count", type=int, default=0)
    ap.add_argument("--sim-rc", type=int, default=None,
                    help="sim process return code from run_verilator.py (parsed from "
                         "the log's exit:<rc> when omitted). A non-zero rc fail-closes valid.")
    args = ap.parse_args()

    sim_rc = args.sim_rc
    if sim_rc is None and args.sim_log and Path(args.sim_log).is_file():
        # Recover rc from the trailing `exit:<rc>` the rendered script writes.
        m = re.findall(r"exit:(\d+)", Path(args.sim_log).read_text(errors="replace"))
        if m:
            sim_rc = int(m[-1])

    report = parse_verilator(
        args.summary, args.sim_log, args.design_name, args.stamp, args.rtl_artifact,
        args.target_pct, args.branch_floor, args.toggle_floor, args.iteration_count,
        sim_rc=sim_rc)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 0 if report["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
