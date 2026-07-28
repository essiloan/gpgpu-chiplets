#!/home/s8/Babel/.venv/bin/python
"""parse_cov.py — Phase 3: parse IMC coverage reports into the canonical JSON.

Consumes the report files written by `cov_report_<stamp>.tcl`:
  - cov_summary_<stamp>.rpt     per-metric line/branch/toggle/functional %
  - uncovered_bins_<stamp>.rpt  functional bins with hits == 0
  - code_cov_<stamp>.rpt        instance-level code coverage

Outputs BOTH:
  - coverage.json       (intermediate, with inputs[] traceability)
  - test_report.json    (per .claude/schemas/test_report.schema.json, NESTED)

Output Contract is IDENTICAL to the open-source version:
  functional_coverage, code_coverage{line,branch,toggle},
  meets_target (functional==100 AND line==100 AND branch>=95 AND toggle>=90),
  uncovered_bins[].

Fail-closed: missing reports / unparseable data → valid=false, never 100%.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

# IMC summary table row, e.g.:
#   Line          85.43%
#   Branch        72.91%
#   Toggle        61.20%
#   Functional   100.00%
# Some IMC versions print:  Line Coverage    85.43 %  (123/144)
METRIC_RE = re.compile(
    r"^\s*(?P<metric>line|branch|toggle|functional)\s*(?:coverage)?\s*[:=]?\s*"
    r"(?P<pct>\d+(?:\.\d+)?)\s*%",
    re.IGNORECASE | re.MULTILINE,
)
# Fallback:  Line      123/144    85.43%
FRACTION_RE = re.compile(
    r"^\s*(?P<metric>line|branch|toggle|functional)\s*(?:coverage)?\s*"
    r"(?P<hits>\d+)\s*/\s*(?P<total>\d+)\s*(?P<pct>\d+(?:\.\d+)?)\s*%",
    re.IGNORECASE | re.MULTILINE,
)

# Uncovered bin lines (functional):
#   cg_xxx.bin_name          0 hits
#   Covergroup: cg_xxx  Bin: bin_name  Hits: 0
BIN_RE_A = re.compile(r"^\s*(?P<grp>\w+)\.(?P<bin>\S+)\s+(?P<hits>\d+)\s*hits?",
                       re.IGNORECASE)
BIN_RE_B = re.compile(r"Covergroup:\s*(?P<grp>\S+)\s+Bin:\s*(?P<bin>\S+)\s+Hits:\s*(?P<hits>\d+)",
                       re.IGNORECASE)

# Functional coverage from sim log (Xcelium $display):  Coverage: 87.5%
SIM_COV_RE = re.compile(r"Coverage:\s*(\d+(?:\.\d+)?)\s*%", re.IGNORECASE)


def functional_from_simlog(sim_log: str) -> float | None:
    """The ONE metric obtainable without IMC: functional % the testbench prints via $display.
    Probed 2026-07-09: xcelium 26.03 has NO TCL `coverage report` text path (NEDMOD) and no UCIS
    python lib is installed, so line/branch/toggle are unmeasurable without IMC. Functional from
    the covergroup $display in the sim log is the only honest IMC-free signal."""
    if not sim_log or not Path(sim_log).is_file():
        return None
    sims = [float(m.group(1)) for m in SIM_COV_RE.finditer(Path(sim_log).read_text(errors="replace"))]
    return max(sims) if sims else None


def parse_simlog_only(sim_log: str, design_name: str, stamp: str, reason: str) -> dict:
    """Honest IMC-absent partial report: surface functional (from simlog), leave structural
    (line/branch/toggle) as null — NOT fabricated. valid=False (structural unmeasurable), so the
    gate stays fail-closed unless an explicit coverage_waiver authorizes the gap."""
    func = functional_from_simlog(sim_log)
    return {
        "valid": False,
        "error": f"{reason} — structural coverage (line/branch/toggle) unmeasurable without IMC; "
                 f"functional extracted from simlog only",
        "coverage_engine": "simlog-functional-only (IMC absent)",
        "design_name": design_name,
        "stamp": stamp,
        "functional_coverage": round(func, 2) if func is not None else None,
        "code_coverage": None,   # line/branch/toggle NOT measured — honest null, never fabricated
        "meets_target": False,
        "sim_log": sim_log,
    }


def _grab_metric(text: str, metric: str) -> float | None:
    """Return the percentage for a metric, trying % form then fraction form."""
    for m in METRIC_RE.finditer(text):
        if m.group("metric").lower() == metric.lower():
            return float(m.group("pct"))
    for m in FRACTION_RE.finditer(text):
        if m.group("metric").lower() == metric.lower():
            return float(m.group("pct"))
    return None


def _parse_uncovered(text: str) -> list[dict]:
    bins = []
    seen = set()
    for m in BIN_RE_A.finditer(text):
        grp, bin_, hits = m.group("grp"), m.group("bin"), int(m.group("hits"))
        key = (grp, bin_)
        if key in seen:
            continue
        seen.add(key)
        bins.append({"group": grp, "bin": bin_, "hits": hits})
    for m in BIN_RE_B.finditer(text):
        grp, bin_, hits = m.group("grp"), m.group("bin"), int(m.group("hits"))
        key = (grp, bin_)
        if key in seen:
            continue
        seen.add(key)
        bins.append({"group": grp, "bin": bin_, "hits": hits})
    return bins


def _sha256(path: str) -> str:
    if not path or not Path(path).is_file():
        return ""
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _tests_from_sim_log(sim_log: str) -> list[dict]:
    """Best-effort parse of per-test results from the Xcelium log.

    Xcelium prints test boundaries like:  xcelium> run; TEST_NAME=foo
    and  TOF: PASSED  /  TOF: FAILED  /  $finish reached. Use whatever is present.

    ⚠️ NO FABRICATION (verification refactor §5.4 / NEG-004): when the log carries no
    parseable per-test verdict marker, we DO NOT invent a passing `{regression: pass}`
    entry. Instead we surface a single `not_run` entry so the gate's `all_tests_pass`
    predicate (which now requires a non-empty tests list AND every status == "pass")
    fail-closes. A missing simlog is likewise `not_run`, never a synthetic pass."""
    # status enum MUST be {pass,fail,skip,not_run} — matches test_report.schema.json AND
    # the test-gate `all_tests_pass` predicate in _gate_common/gate_runner.py (== "pass").
    tests = []
    if not sim_log or not Path(sim_log).is_file():
        return [{"name": "regression", "status": "not_run",
                 "log": sim_log or "", "reason": "sim log absent"}]
    text = Path(sim_log).read_text(errors="replace")
    cur_name = None
    for line in text.splitlines():
        nm = re.search(r"TEST_NAME\s*=\s*(\S+)", line)
        if nm:
            cur_name = nm.group(1)
            continue
        if re.search(r"PASSED|TOF.*PASSED|Test Passed", line, re.IGNORECASE):
            tests.append({"name": cur_name or "test", "status": "pass", "log": sim_log})
            cur_name = None
        elif re.search(r"FAILED|TOF.*FAILED|Test Failed", line, re.IGNORECASE):
            tests.append({"name": cur_name or "test", "status": "fail", "log": sim_log})
            cur_name = None
    if not tests:
        # Ran but produced no verdict marker — NOT a pass. fail-closed.
        tests = [{"name": "regression", "status": "not_run", "log": sim_log,
                  "reason": "no PASSED/FAILED verdict marker in sim log"}]
    return tests


def parse_coverage(out_dir: str, stamp: str, sim_log: str, design_name: str,
                   rtl_artifact: str, target_pct: float,
                   branch_floor: float, toggle_floor: float) -> dict:
    od = Path(out_dir)
    summary = (od / f"cov_summary_{stamp}.rpt")
    uncovered = (od / f"uncovered_bins_{stamp}.rpt")
    code_cov = (od / f"code_cov_{stamp}.rpt")

    summary_text = summary.read_text(errors="replace") if summary.is_file() else ""
    uncovered_text = uncovered.read_text(errors="replace") if uncovered.is_file() else ""
    code_text = code_cov.read_text(errors="replace") if code_cov.is_file() else ""

    all_text = "\n".join([summary_text, code_text])

    line_cov = _grab_metric(all_text, "line")
    branch_cov = _grab_metric(all_text, "branch")
    toggle_cov = _grab_metric(all_text, "toggle")
    func_cov = _grab_metric(all_text, "functional")

    # Cross-check functional coverage from sim log (covergroup $display)
    sim_func = None
    if sim_log and Path(sim_log).is_file():
        sims = [float(m.group(1)) for m in SIM_COV_RE.finditer(Path(sim_log).read_text(errors="replace"))]
        if sims:
            sim_func = max(sims)  # take the best/last reported

    # Fail-closed: if functional missing from IMC, use sim log; if both missing, fail.
    if func_cov is None and sim_func is not None:
        func_cov = sim_func
    if func_cov is None or line_cov is None or branch_cov is None or toggle_cov is None:
        valid = False
        return {
            "valid": False,
            "error": (f"missing metrics in IMC reports "
                      f"(line={line_cov} branch={branch_cov} toggle={toggle_cov} func={func_cov})"),
            "design_name": design_name, "stamp": stamp,
        }
    valid = True

    uncovered_bins = _parse_uncovered(uncovered_text)

    meets_target = (
        func_cov >= target_pct
        and line_cov >= target_pct
        and branch_cov >= branch_floor
        and toggle_cov >= toggle_floor
    )

    inputs = [
        {"path": sim_log or "", "sha256": _sha256(sim_log)},
        {"path": rtl_artifact or "", "sha256": _sha256(rtl_artifact)},
    ]

    coverage = {
        "design_name": design_name,
        "stamp": stamp,
        "valid": valid,
        "functional_coverage": round(func_cov, 2),
        "code_coverage": {
            "line": round(line_cov, 2),
            "branch": round(branch_cov, 2),
            "toggle": round(toggle_cov, 2),
        },
        "meets_target": meets_target,
        "target_pct": target_pct,
        "branch_floor": branch_floor,
        "toggle_floor": toggle_floor,
        "uncovered_bins": uncovered_bins,
        "inputs": inputs,
        "reports": {
            "summary": str(summary),
            "uncovered_bins": str(uncovered),
            "code_cov": str(code_cov),
        },
    }
    return coverage


def build_test_report(coverage: dict, sim_log: str, iteration_count: int) -> dict:
    """Assemble the schema-compliant test_report.json (nested, fix C-01)."""
    return {
        "design_name": coverage["design_name"],
        "stamp": coverage["stamp"],
        "valid": coverage["valid"],
        "functional_coverage": coverage["functional_coverage"],
        "code_coverage": coverage["code_coverage"],   # nested {line,branch,toggle}
        "meets_target": coverage["meets_target"],
        "tests": _tests_from_sim_log(sim_log),
        "inputs": coverage["inputs"],
        "iteration_count": iteration_count,
        "uncovered_bins": coverage["uncovered_bins"],
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--sim-log", required=True)
    ap.add_argument("--rtl-artifact", default=None)
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--target-pct", type=float, default=100.0)
    ap.add_argument("--branch-floor", type=float, default=95.0)
    ap.add_argument("--toggle-floor", type=float, default=90.0)
    ap.add_argument("--iteration-count", type=int, default=0)
    ap.add_argument("--coverage-json", required=True)
    ap.add_argument("--test-report", required=True)
    args = ap.parse_args()

    cov = parse_coverage(args.out_dir, args.stamp, args.sim_log,
                         args.design_name, args.rtl_artifact,
                         args.target_pct, args.branch_floor, args.toggle_floor)
    Path(args.coverage_json).parent.mkdir(parents=True, exist_ok=True)
    Path(args.coverage_json).write_text(json.dumps(cov, indent=2))

    if cov["valid"]:
        tr = build_test_report(cov, args.sim_log, args.iteration_count)
        Path(args.test_report).write_text(json.dumps(tr, indent=2))
        print(json.dumps(tr, indent=2))
    else:
        Path(args.test_report).write_text(json.dumps(cov, indent=2))
        print(json.dumps(cov, indent=2))
    return 0 if cov["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
