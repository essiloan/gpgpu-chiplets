#!/home/s8/Babel/.venv/bin/python
"""WP-LINK test-package local compile + self-test runner (RTL-C-0021).

Uses rtl_job_runner.py for every EDA binary invocation (per Phase-E hook).
Backend: verilator 5.050 (primary), GCC-13 + -fcoroutines for --timing.

For each top (tb_hipi_endpoint / tb_hipi_mem_cdc_bridge / tb_hipi_ctrl_cdc_bridge):
  1. compile (verilator --cc --build --binary --timing + coverage flags)
  2. run with finite watchdog (TB embeds WATCHDOG_CYCLES)
  3. parse stdout for BB_TEST_BEGIN/CHECK/END markers
  4. aggregate self_test.json

Coverage: Verilator line/branch/toggle via --coverage-line --coverage-branch
--coverage-toggle; verilator_coverage aggregates to a summary JSON written to
results/<top>_coverage_summary.json.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PKG = HERE
SRC = PKG / "src"
LOGS = PKG / "logs"
SIM = PKG / "sim_work"
RESULTS = PKG / "results"
RTL_ROOT = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0021/src/rtl")
RUNNER = Path("/home/s8/Babel/.claude/scripts/rtl_job_runner.py")
PY = "/home/s8/Babel/.venv/bin/python"
VERILATOR = "/home/s8/.local/bin/verilator"
VERILATOR_COV = "/home/s8/.local/bin/verilator_coverage"
GCC_ENABLE = "/opt/rh/gcc-toolset-13/enable"

LOGS.mkdir(parents=True, exist_ok=True)
SIM.mkdir(parents=True, exist_ok=True)
RESULTS.mkdir(parents=True, exist_ok=True)

TESTS = [
    {
        "test_id": "T-LINK-001-TO-007",
        "tb": "tb_hipi_endpoint",
        "dut_files": [RTL_ROOT / "io/hipi_endpoint.sv"],
        "tb_files": [SRC / "tb_hipi_endpoint.sv",
                     SRC / "wp_link_cov.sv",
                     SRC / "wp_link_sva.sv"],
        "top": "tb_hipi_endpoint",
        "timeout_s": 240,
    },
    {
        "test_id": "T-LINK-100-TO-105",
        "tb": "tb_hipi_mem_cdc_bridge",
        "dut_files": [RTL_ROOT / "io/hipi_mem_cdc_bridge.sv"],
        "tb_files": [SRC / "tb_hipi_mem_cdc_bridge.sv",
                     SRC / "wp_link_cov.sv",
                     SRC / "wp_link_sva.sv"],
        "top": "tb_hipi_mem_cdc_bridge",
        "timeout_s": 240,
    },
    {
        "test_id": "T-LINK-200-TO-205",
        "tb": "tb_hipi_ctrl_cdc_bridge",
        "dut_files": [RTL_ROOT / "ctrl/hipi_ctrl_cdc_bridge.sv"],
        "tb_files": [SRC / "tb_hipi_ctrl_cdc_bridge.sv",
                     SRC / "wp_link_cov.sv",
                     SRC / "wp_link_sva.sv"],
        "top": "tb_hipi_ctrl_cdc_bridge",
        "timeout_s": 240,
    },
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def run_job_runner(job: dict) -> tuple[int, str]:
    """Submit one job via rtl_job_runner; return (rc, raw_combined_output)."""
    cfg_path = LOGS / f"{job['job_id']}.job.json"
    cfg_path.write_text(json.dumps(job, indent=2))
    proc = subprocess.run(
        [PY, str(RUNNER), "run", "--config", str(cfg_path)],
        capture_output=True,
        text=True,
        timeout=job.get("timeout_s", 600) + 120,
    )
    result_path = LOGS / "job_logs" / f"{job['job_id']}.result.json"
    result = {}
    if result_path.exists():
        result = json.loads(result_path.read_text())
    rc = result.get("rc", proc.returncode if proc.returncode is not None else 1)
    stdout_path = LOGS / "job_logs" / f"{job['job_id']}.stdout.log"
    stderr_path = LOGS / "job_logs" / f"{job['job_id']}.stderr.log"
    combined = ""
    if stdout_path.exists():
        combined += stdout_path.read_text(errors="replace")
    if stderr_path.exists():
        combined += "\n---STDERR---\n" + stderr_path.read_text(errors="replace")
    combined += f"\n[runner proc rc={proc.returncode} result_rc={result.get('rc')}]"
    return int(rc) if isinstance(rc, int) else 1, combined


def parse_markers(stdout: str) -> dict:
    """Extract BB_TEST_BEGIN / BB_CHECK / BB_TEST_END markers from sim output."""
    begins = re.findall(r"BB_TEST_BEGIN\s+test_id=(\S+)\s+kind=(\S+)\s+seed=(\S+)", stdout)
    checks = re.findall(r"BB_CHECK\s+name=(\S+)\s+status=(\S+)\s+count=(\d+)", stdout)
    ends = re.findall(r"BB_TEST_END\s+verdict=(\S+)\s+errors=(\d+)\s+warnings=(\d+)\s+sim_time_fs=(\d+)", stdout)
    return {
        "test_begin_count": len(begins),
        "test_begin_ids": [b[0] for b in begins],
        "check_count": len(checks),
        "check_pass": sum(1 for c in checks if c[1] == "PASS"),
        "check_fail": sum(1 for c in checks if c[1] == "FAIL"),
        "check_warn": sum(1 for c in checks if c[1] == "WARN"),
        "end_count": len(ends),
        "final_verdict": ends[-1][0] if ends else None,
        "final_errors": int(ends[-1][1]) if ends else None,
        "final_warnings": int(ends[-1][2]) if ends else None,
    }


def build_and_run_test(test: dict) -> dict:
    """Compile + run a single test, return per-test result dict."""
    work = SIM / test["top"]
    work.mkdir(parents=True, exist_ok=True)
    (work / "obj").mkdir(parents=True, exist_ok=True)
    # Verilator file list (DUT first, then TB + cov + sva)
    flist = work / "filelist.f"
    with flist.open("w") as f:
        for d in test["dut_files"]:
            f.write(str(d) + "\n")
        for d in test["tb_files"]:
            f.write(str(d) + "\n")
    cmd = [
        VERILATOR,
        "--binary",
        "--timing",                 # SV delay support (#(CLK_PERIOD/2))
        # Verilator 5.050 has no --coverage-branch; --coverage enables
        # line+toggle+expr+fsm+user (the OSS coverage family).
        "--coverage",
        "--coverage-underscore",    # cover internal regs (not just public)
        "-Wno-fatal",
        "-Wno-WIDTHEXPAND",
        "-Wno-UNOPTFLAT",
        "-Wno-UNUSEDPARAM",
        "-Wno-UNUSED",
        "-Wno-DECLFILENAME",
        "-Wno-MULTIDRIVEN",
        "-Wno-INITIALDLY",
        "-Wno-PINMISSING",
        "-Wno-IMPLICIT",
        "-Wno-CASEINCOMPLETE",
        "-Wno-PINCONNECTEMPTY",
        "-Wno-CMPCONST",
        "-Wno-UNUSEDSIGNAL",
        "-CFLAGS", "-fcoroutines",
        "-f", str(flist),
        "--top-module", test["top"],
        "-Mdir", str(work / "obj"),
        "--build-jobs", "4",
        "-o", str(work / ("V" + test["top"])),
    ]
    # Ensure gcc-13 is active for --timing -fcoroutines (pitfall #3)
    build_job = {
        "job_id": f"build_{test['top']}",
        "command": ["bash", "-c", f"source {GCC_ENABLE} 2>/dev/null; exec {shlex.join(cmd)}"],
        "shell": False,
        "cwd": str(work),
        "timeout_s": test["timeout_s"],
        "env": {},
        "declared_typed_status": "unknown",
        "log_dir": str(LOGS),
        "expect_rc": 0,
    }
    rc, out = run_job_runner(build_job)
    build_ok = (rc == 0)
    if not build_ok:
        return {
            "test_id": test["test_id"],
            "top": test["top"],
            "build_status": "FAIL",
            "build_rc": rc,
            "sim_status": "NOT_RUN",
            "markers": None,
            "build_log_tail": out[-2500:],
        }

    # Run
    binpath = work / ("V" + test["top"])
    run_job = {
        "job_id": f"run_{test['top']}",
        "command": [str(binpath)],
        "shell": False,
        "cwd": str(work),
        "timeout_s": test["timeout_s"],
        "env": {},
        "declared_typed_status": "unknown",
        "log_dir": str(LOGS),
        "expect_rc": 0,
    }
    rc, out = run_job_runner(run_job)
    markers = parse_markers(out)

    # Aggregate verilator_coverage if a coverage data file was produced
    coverage_summary = None
    cov_data = work / "obj" / "coverage.dat"
    if not cov_data.exists():
        # Verilator writes logs/coverage.dat by default when --coverage-* is set
        cov_data = work / "coverage.dat"
    if cov_data.exists():
        agg_cmd = [VERILATOR_COV, "--json", "--write-info",
                   str(RESULTS / f"{test['top']}_cov.info"), str(cov_data)]
        agg_job = {
            "job_id": f"covagg_{test['top']}",
            "command": ["bash", "-c", f"source {GCC_ENABLE} 2>/dev/null; exec {shlex.join(agg_cmd)}"],
            "shell": False,
            "cwd": str(work),
            "timeout_s": 120,
            "env": {},
            "declared_typed_status": "unknown",
            "log_dir": str(LOGS),
            "expect_rc": 0,
        }
        agg_rc, agg_out = run_job_runner(agg_job)
        coverage_summary = {
            "cov_data_path": str(cov_data),
            "aggregate_rc": agg_rc,
            "aggregate_tail": agg_out[-500:],
        }

    return {
        "test_id": test["test_id"],
        "top": test["top"],
        "build_status": "PASS",
        "build_rc": 0,
        "sim_status": "PASS" if (rc == 0 and markers.get("final_verdict") == "PASS") else "FAIL",
        "sim_rc": rc,
        "markers": markers,
        "coverage": coverage_summary,
        "sim_log_tail": out[-1500:],
    }


def main() -> int:
    results = []
    for t in TESTS:
        print(f"[WP-LINK] building+running {t['test_id']} ({t['top']})...", flush=True)
        try:
            r = build_and_run_test(t)
        except Exception as e:
            r = {
                "test_id": t["test_id"],
                "top": t["top"],
                "build_status": "EXC",
                "sim_status": "NOT_RUN",
                "error": str(e),
            }
        print(f"  -> build={r['build_status']} sim={r.get('sim_status','?')} verdict={r.get('markers',{}).get('final_verdict') if r.get('markers') else 'n/a'}", flush=True)
        (LOGS / f"self_test_{t['top']}.json").write_text(json.dumps(r, indent=2))
        results.append(r)

    summary = {
        "schema_version": "1.0",
        "package_id": "WP-LINK",
        "verif_candidate_id": "VER-C-RTL-C-0021",
        "run_tag": "run-1784662084",
        "backend": "verilator-5.050",
        "tests": results,
        "all_builds_pass": all(r["build_status"] == "PASS" for r in results),
        "all_sims_pass": all(r.get("sim_status") == "PASS" for r in results),
        "all_markers_emitted": all(
            r.get("markers") and r["markers"].get("end_count", 0) >= 1 for r in results
        ),
    }
    summary_path = PKG / "self_test.json"
    summary_path.write_text(json.dumps(summary, indent=2))
    print(f"\n[WP-LINK] self_test summary -> {summary_path}", flush=True)
    print(f"  builds_pass={summary['all_builds_pass']} sims_pass={summary['all_sims_pass']} markers_emitted={summary['all_markers_emitted']}", flush=True)
    return 0 if (summary["all_builds_pass"] and summary["all_sims_pass"] and summary["all_markers_emitted"]) else 1


if __name__ == "__main__":
    sys.exit(main())
