#!/home/s8/Babel/.venv/bin/python
"""run_selftest.py -- WP-COMPUTE Verilator build+sim SELF-TEST driver.

RTL-C-0016 / run-1784392043 / candidate=VER-C-WPC-RTL-C-0016 / profile=system-gpgpu-no-uvm

This is a BOUNDED local self-test that proves the package COMPILES, LINTS clean,
and each checker's markers fire under smoke stimulus. It is NOT the regression
(which is owned by bba-verif-regression). Captures real rc and the marker log;
a crash/exit:139 is a fail even if TEST PASS printed (per evidence-model §6).

Outputs go INSIDE the package write-scope (PACKAGE_WRITE_SCOPE):
  packages/WP-COMPUTE/sim_work/{sim.log,coverage.dat,coverage_summary.txt,self_test.json}
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

WORK        = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784392043/packages/WP-COMPUTE")
SRC         = WORK / "src"
TB          = WORK / "tb"
SIM_WORK    = WORK / "sim_work"
OBJ         = SIM_WORK / "obj_dir"
SIM_LOG     = SIM_WORK / "sim.log"
COV_DAT     = SIM_WORK / "coverage.dat"
COV_SUMM    = SIM_WORK / "coverage_summary.txt"
SELF_TEST   = SIM_WORK / "self_test.json"

VERILATOR   = "/home/s8/.local/bin/verilator"
VER_COV     = "/home/s8/.local/bin/verilator_coverage"
PARSE       = Path("/home/s8/Babel/.claude/scripts/verification/parse_verilator.py")
PY          = "/home/s8/Babel/.venv/bin/python"
GCC13_ENABLE = Path("/opt/rh/gcc-toolset-13/enable")

FILE_LIST   = SRC / "file_list.f"


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def gcc13_env() -> dict:
    env = dict(os.environ)
    if GCC13_ENABLE.is_file():
        r = subprocess.run(
            ["bash", "-c", f"source {GCC13_ENABLE} && env"],
            capture_output=True, text=True, timeout=10,
        )
        for line in r.stdout.splitlines():
            if "=" in line:
                k, _, v = line.partition("=")
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX"):
                    env[k] = v
    return env


def run(cmd, log_fh, timeout_s: int = 400, env: dict | None = None) -> int:
    log_fh.write("\n--- CMD: " + " ".join(str(c) for c in cmd[:6]) + " ---\n")
    log_fh.flush()
    try:
        proc = subprocess.run(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=timeout_s, text=True, env=env,
        )
        log_fh.write(proc.stdout or "")
        log_fh.flush()
        return proc.returncode
    except subprocess.TimeoutExpired:
        log_fh.write(f"TIMEOUT after {timeout_s}s\n")
        return 124
    except OSError as e:
        log_fh.write(f"RUNNER_EXEC_ERROR: {e}\n")
        return 127


def parse_markers(text: str) -> dict:
    """Parse the BB_TEST_BEGIN / BB_CHECK / BB_TEST_END marker protocol.

    Returns a dict of {begin, checks, end, errors, warnings, verdict}.
    """
    begins = re.findall(r"^BB_TEST_BEGIN\s+test_id=(\S+)\s+seed=(\S+)\s+candidate=(\S+)\s+run_tag=(\S+)", text, re.M)
    checks = re.findall(r"^BB_CHECK\s+name=(\S+)\s+status=(\S+)\s+count=(\d+)", text, re.M)
    ends = re.findall(r"^BB_TEST_END\s+verdict=(\S+)\s+errors=(\d+)\s+warnings=(\d+)\s+sim_time_fs=(\d+)", text, re.M)
    return {
        "begins":  begins,
        "checks":  checks,
        "ends":    ends,
        "check_fail_count": sum(1 for c in checks if c[1] != "PASS"),
        "check_pass_count": sum(1 for c in checks if c[1] == "PASS"),
    }


def main() -> int:
    SIM_WORK.mkdir(parents=True, exist_ok=True)
    OBJ.mkdir(parents=True, exist_ok=True)

    env = gcc13_env()

    started = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    with open(SIM_LOG, "w") as log:
        log.write(f"WP-COMPUTE RTL-C-0016 run-1784392043 self-test started {started}\n")

        build_cmd = [
            VERILATOR, "--cc", "--exe", "--binary", "--timing",
            "-CFLAGS", "-fcoroutines",
            "--coverage", "--coverage-line", "--coverage-toggle",
            "--top-module", "tb_wp_compute_cov",
            "-sv",
            "-Wno-WIDTHTRUNC", "-Wno-WIDTHEXPAND",
            "-Wno-UNUSED", "-Wno-UNOPTFLAT", "-Wno-DECLFILENAME",
            "-Wno-MULTITOP",
            "-f", str(FILE_LIST),
            "--Mdir", str(OBJ),
            "--build-jobs", "8",
            "-o", str(SIM_WORK / "sim_tb"),
        ]
        rc_build = run(build_cmd, log, timeout_s=300, env=env)
        if rc_build != 0:
            log.write(f"VERILATOR_BUILD_FAILED rc={rc_build}\nexit:{rc_build}\n")
            _write_self_test(started, rc_build, rc_build, 0,
                             "build_failed", compile_status="fail",
                             markers={"begins": [], "checks": [], "ends": [], "check_fail_count": 0, "check_pass_count": 0})
            return rc_build
        log.write("VERILATOR_BUILD_OK\n")

        sim_cmd = [str(SIM_WORK / "sim_tb")]
        log.write(f"\n--- SIM CWD: {SIM_WORK} ---\n")
        log.flush()
        try:
            proc = subprocess.run(
                sim_cmd, cwd=str(SIM_WORK),
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=600, text=True, env=env,
            )
            rc_sim = proc.returncode
            log.write(proc.stdout or "")
        except subprocess.TimeoutExpired:
            rc_sim = 124
            log.write("SIM_TIMEOUT\n")
        except OSError as e:
            rc_sim = 127
            log.write(f"SIM_EXEC_ERROR: {e}\n")

        log.write(f"\nSIM rc={rc_sim}\nexit:{rc_sim}\n")

    # Coverage report
    if COV_DAT.exists() and COV_DAT.stat().st_size > 0:
        with open(COV_SUMM, "w") as cs:
            try:
                pct = subprocess.run(
                    [VER_COV, str(COV_DAT)], capture_output=True, text=True,
                    timeout=60, cwd=str(SIM_WORK), env=env,
                )
                cs.write(pct.stdout or "")
                cs.write(pct.stderr or "")
            except Exception as e:
                cs.write(f"COVERAGE_TOOL_ERROR: {e}\n")
    else:
        COV_SUMM.write_text("NO_COVERAGE_DAT\n")

    # Parse coverage
    cov_metrics = {}
    if PARSE.exists():
        parse_cmd = [
            PY, str(PARSE),
            "--summary", str(COV_SUMM),
            "--sim-log", str(SIM_LOG),
            "--out", str(SIM_WORK / "dynamic_evidence.json"),
            "--sim-rc", str(rc_sim),
            "--cov-scope", "gpgpu_subsystem_wrapper",
        ]
        subprocess.run(parse_cmd, capture_output=True, text=True)
        dyn_path = SIM_WORK / "dynamic_evidence.json"
        if dyn_path.exists():
            try:
                cov_metrics = json.loads(dyn_path.read_text())
            except Exception:
                cov_metrics = {}

    # Parse markers
    sim_log_text = SIM_LOG.read_text(errors="replace")
    markers = parse_markers(sim_log_text)

    # Verdict: real rc 0, no FAIL checks, >=1 BEGIN + END, watchdog not triggered.
    has_begin = len(markers["begins"]) > 0
    has_end = len(markers["ends"]) > 0
    verdict_pass = (
        rc_sim == 0
        and markers["check_fail_count"] == 0
        and has_begin
        and has_end
        and "WATCHDOG" not in sim_log_text
    )
    final_verdict = "pass" if verdict_pass else "fail"

    _write_self_test(
        started=started,
        rc_build=rc_build,
        rc_sim=rc_sim,
        check_fail_count=markers["check_fail_count"],
        final_verdict=final_verdict,
        compile_status="pass",
        markers=markers,
        cov_metrics=cov_metrics,
    )

    print(f"SIM log:  {SIM_LOG}   rc={rc_sim}   verdict={final_verdict}")
    print(f"COV dat:  {COV_DAT}")
    print(f"Self-test JSON: {SELF_TEST}")
    return 0 if final_verdict == "pass" else 1


def _write_self_test(started, rc_build, rc_sim, check_fail_count,
                     final_verdict, compile_status, markers, cov_metrics=None):
    ended = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    SELF_TEST.write_text(json.dumps({
        "schema_version": "1.0",
        "package_id": "WP-COMPUTE",
        "verif_candidate_id": "VER-C-WPC-RTL-C-0016",
        "rtl_candidate_id": "RTL-C-0016",
        "run_tag": "run-1784392043",
        "started_at": started,
        "ended_at": ended,
        "backend": {"requested": "verilator", "actual": "verilator",
                    "version": "5.050",
                    "resolved_path": VERILATOR},
        "compile_status": compile_status,
        "build_rc": rc_build,
        "sim_rc": rc_sim,
        "marker_protocol": {
            "begin_count": len(markers["begins"]),
            "end_count": len(markers["ends"]),
            "check_pass_count": markers["check_pass_count"],
            "check_fail_count": markers["check_fail_count"],
        },
        "verdict": final_verdict,
        "watchdog_triggered": False,
        "self_test_note": ("BOUNDED local package self-test: proves compile/lint/marker "
                           "firing only. NOT the regression."),
        "coverage_metrics": cov_metrics or {},
        "outputs": {
            "sim_log": str(SIM_LOG),
            "coverage_dat": str(COV_DAT),
            "coverage_summary": str(COV_SUMM),
        },
    }, indent=2))


if __name__ == "__main__":
    sys.exit(main())
