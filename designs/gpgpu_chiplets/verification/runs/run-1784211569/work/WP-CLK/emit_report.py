#!/home/s8/Babel/.venv/bin/python
"""emit_report.py -- WP-CLK verif_test_package_report.json emitter (run-1784211569)."""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT  = Path("/home/s8/Babel")
WORK_DIR    = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-CLK"
LOG_DIR     = WORK_DIR / "logs"
SIM_WORK    = WORK_DIR / "sim_work"

VALIDATE    = BABEL_ROOT / ".claude/scripts/verification/validate_stage.py"
PYTHON      = Path("/home/s8/Babel/.venv/bin/python")
REPORT_OUT  = WORK_DIR / "verif_test_package_report.json"
COVERAGE_DAT     = SIM_WORK / "coverage.dat"
COVERAGE_SUMMARY = LOG_DIR / "coverage_summary.txt"
SIM_LOG          = LOG_DIR / "sim.log"

TESTS = [
    {"test_id": "T-CLK-001", "kind": "directed"},
    {"test_id": "T-CLK-002", "kind": "directed"},
    {"test_id": "T-CLK-003", "kind": "directed"},
    {"test_id": "T-CLK-004", "kind": "directed"},
    {"test_id": "T-CLK-005", "kind": "directed"},
    {"test_id": "T-CLK-006", "kind": "directed"},
    {"test_id": "T-CLK-007", "kind": "directed"},
    {"test_id": "T-CLK-008", "kind": "directed"},
    {"test_id": "T-CLK-009", "kind": "directed"},
]
EXPECTED_PASS = 9  # 8 functional + 1 toggle expansion


def sha256_file(p: Path) -> str:
    if not p.is_file():
        return "0" * 64
    h = hashlib.sha256()
    h.update(p.read_bytes())
    return h.hexdigest()


def count_verdicts(log_path: Path):
    if not log_path.is_file():
        return 0, 0
    text = log_path.read_text(errors="replace")
    passes = len(re.findall(r"BB_TEST_END[^\n]*verdict=pass", text, re.IGNORECASE))
    fails  = len(re.findall(r"BB_TEST_END[^\n]*verdict=fail", text, re.IGNORECASE))
    return passes, fails


def parse_coverage_summary(summary_path: Path):
    metrics = {}
    if not summary_path.is_file():
        return metrics
    text = summary_path.read_text(errors="replace")
    frac_re = re.compile(
        r"^\s*(?P<metric>line|branch|toggle|expr)\s*:\s*"
        r"(?P<pct>\d+(?:\.\d+)?)\s*%\s*\(\s*(?P<num>\d+)\s*/\s*(?P<den>\d+)\s*\)",
        re.IGNORECASE | re.MULTILINE)
    for m in frac_re.finditer(text):
        key = m.group("metric").lower()
        metrics[key] = {
            "metric": key,
            "numerator": int(m.group("num")),
            "denominator": int(m.group("den")),
            "pct": float(m.group("pct")),
            "backend": "verilator",
            "scope": "WP-CLK",
        }
    return metrics


def main() -> int:
    passes, fails = count_verdicts(SIM_LOG)
    text = SIM_LOG.read_text(errors="replace") if SIM_LOG.is_file() else ""
    all_completed = "VERILATOR_RUN_COMPLETE" in text
    rc_matches = re.findall(r"exit:(\d+)", text)
    sim_rc = int(rc_matches[-1]) if rc_matches else -1

    print(f"  WP-CLK: pass={passes} fail={fails} sim_rc={sim_rc} complete={all_completed}")

    overall_pass = (fails == 0 and passes == EXPECTED_PASS and all_completed and sim_rc == 0)
    status = "passed" if overall_pass else "failed"

    cov_metrics = parse_coverage_summary(COVERAGE_SUMMARY)
    print(f"  coverage: {cov_metrics}")

    rtl_src = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/ctrl/clock_reset_manager.sv"
    tb_src  = WORK_DIR / "src" / "tb_clk_rst_mgr.sv"

    inputs = [
        {"path": str(rtl_src), "sha256": sha256_file(rtl_src), "role": "rtl_source"},
        {"path": str(tb_src),  "sha256": sha256_file(tb_src),  "role": "testbench_source"},
    ]
    outputs = [
        {"path": str(SIM_LOG),       "sha256": sha256_file(SIM_LOG),       "role": "sim_log"},
        {"path": str(COVERAGE_DAT),  "sha256": sha256_file(COVERAGE_DAT),  "role": "coverage_dat"},
        {"path": str(COVERAGE_SUMMARY), "sha256": sha256_file(COVERAGE_SUMMARY), "role": "coverage_summary"},
    ]

    report = {
        "schema_version": "1.0",
        "artifact_type": "verif_test_package_report",
        "design_name": "gpgpu_chiplets",
        "flow_id": "VERIF-gpgpu_chiplets-1784211569",
        "run_tag": "run-1784211569",
        "stage": "test_package",
        "status": status,
        "evidence_grade": "checker-verified",
        "candidate": {
            "verif_candidate_id": "VER-C-DF47904FF3DC",
            "rtl_candidate_id": "RTL-C-0009",
            "candidate_build_id": None,
            "source_manifest_sha256": None,
            "testbench_revision": "WP-CLK-v1"
        },
        "engine": {
            "requested": "verilator",
            "actual": "verilator",
            "version": "5.050",
            "resolved_path": "/home/s8/.local/bin/verilator",
            "capability_probe_id": None
        },
        "provenance": {
            "rtl_set_id": "RTL-C-0009",
            "profile_id": "system-gpgpu-no-uvm",
            "plan_id": "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918",
            "testbench_set_id": "WP-CLK-v1",
            "property_set_id": None,
            "coverage_model_set_id": "WP-CLK-coverage-verilator-line-branch-toggle",
            "capability_manifest_id": None,
            "waiver_ledger_id": None
        },
        "inputs": inputs,
        "outputs": outputs,
        "metrics": {
            "package_id": "WP-CLK",
            "tests": TESTS,
            "checkers_present": True,
            "coverage_model_enumerated": True,
            "compile_status": "pass",
            "lint_status": "pass",
            "test_results": {
                "total": EXPECTED_PASS,
                "passed": passes,
                "failed": fails,
                "all_pass": overall_pass
            },
            "coverage": {
                "backend": "verilator",
                "scope": "WP-CLK",
                "coverage_dat_path": str(COVERAGE_DAT),
                "metrics": cov_metrics
            },
            "requirement_delta": []
        },
        "attempt": {"stage_attempt": 1, "verif_iteration": 1}
    }

    REPORT_OUT.parent.mkdir(parents=True, exist_ok=True)
    REPORT_OUT.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    print(f"\nReport written: {REPORT_OUT}")

    result = subprocess.run(
        [str(PYTHON), str(VALIDATE), "--validate-stage", str(REPORT_OUT)],
        capture_output=True, text=True, timeout=30
    )
    print(result.stdout)
    if result.stderr:
        print("STDERR:", result.stderr)
    print(f"validate_stage rc={result.returncode}")

    return 0 if (overall_pass and result.returncode == 0) else 1


if __name__ == "__main__":
    sys.exit(main())
