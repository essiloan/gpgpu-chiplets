#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-CLK Verilator build+sim driver (run-1784311272 / RTL-C-0012).

Tests clock_reset_manager (M02): POR, reset sequencing, clock qualify, epoch.
Coverage instrumented with --coverage --coverage-line --coverage-toggle.
Coverage.dat written via +verilator+coverage+file+ plusarg.

RTL-C-0012 rebind: only dram_stack_controller.sv changed; clock_reset_manager.sv is
identical to RTL-C-0009 (sha256 d934230b).

Output files:
  logs/verilator_build.log
  logs/sim.log
  sim_work/coverage.dat
  logs/coverage_summary.txt
"""
from __future__ import annotations

import os
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-CLK"
SRC_DIR    = WORK_DIR / "src"
LOG_DIR    = WORK_DIR / "logs"
SIM_WORK   = WORK_DIR / "sim_work"

# RTL-C-0012 candidate path (clock_reset_manager.sv unchanged from RTL-C-0009)
RTL_CTRL = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0012/src/designs/gpgpu_chiplets/rtl/ctrl"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "tb_clk_rst_mgr"
CANDIDATE_ID = "RTL-C-0012"
RUN_TAG      = "run-1784311272"


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 600, label: str = "") -> int:
    print(f"[{stamp()}] {label}: {argv[0]} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with open(str(log_path), "w") as flog:
        try:
            proc = subprocess.run(
                argv, env=env, cwd=cwd,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=timeout_s, text=True,
            )
            flog.write(proc.stdout or "")
            sys.stdout.write(proc.stdout or "")
            rc = proc.returncode
        except subprocess.TimeoutExpired:
            msg = f"\nTIMEOUT after {timeout_s}s\n"
            flog.write(msg)
            print(f"[{stamp()}] TIMEOUT after {timeout_s}s")
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc


def build_env_with_gcc13() -> dict:
    env = dict(os.environ)
    if GCC13_ENABLE.is_file():
        result = subprocess.run(
            ["bash", "-c", f"source {GCC13_ENABLE} && env"],
            capture_output=True, text=True, timeout=15,
        )
        for line in result.stdout.splitlines():
            if "=" in line:
                k, _, v = line.partition("=")
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX", "CPP",
                         "GCC_TOOLSET_VERSION", "MANPATH"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; using default GCC (--timing may fail)")
    return env


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)
    obj_dir = SIM_WORK / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()

    rtl_clk_sv = RTL_CTRL / "clock_reset_manager.sv"
    tb_sv       = SRC_DIR / "tb_clk_rst_mgr.sv"

    for f in [rtl_clk_sv, tb_sv]:
        if not f.is_file():
            print(f"[{stamp()}] ERROR: required file not found: {f}")
            return 1

    sv_sources = [str(rtl_clk_sv), str(tb_sv)]

    build_argv = [
        str(VERILATOR_BIN),
        "--binary",
        "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage",
        "--coverage-line",
        "--coverage-toggle",
        "--assert",
        "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", TOP_MODULE,
        "--build-jobs", "4",
        "-Wall",
        "-Wno-UNUSED",
        "-Wno-UNDRIVEN",
        "-Wno-WIDTH",
        "-Wno-MULTIDRIVEN",
        "-Wno-TIMESCALEMOD",
        "-Wno-INITIALDLY",
        "-Wno-SYNCASYNCNET",
        "-Wno-CASEINCOMPLETE",
    ] + sv_sources

    rc = run_cmd(build_argv, env=env, cwd=str(SIM_WORK),
                 log_path=LOG_DIR / "verilator_build.log",
                 timeout_s=600, label="build")
    if rc != 0:
        print(f"[{stamp()}] BUILD FAILED rc={rc}")
        return rc

    cov_dat  = SIM_WORK / "coverage.dat"
    sim_bin  = obj_dir / f"V{TOP_MODULE}"
    sim_argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
    rc_sim   = run_cmd(sim_argv, env=env, cwd=str(SIM_WORK),
                       log_path=LOG_DIR / "sim.log",
                       timeout_s=300, label="sim")

    with open(str(LOG_DIR / "sim.log"), "a") as flog:
        flog.write(f"\nVERILATOR_RUN_COMPLETE\nexit:{rc_sim}\n")

    if cov_dat.is_file() and cov_dat.stat().st_size > 0:
        run_cmd([str(VER_COV_BIN), str(cov_dat)], env=env, cwd=str(SIM_WORK),
                log_path=LOG_DIR / "coverage_summary.txt",
                timeout_s=60, label="coverage_summary")
    else:
        (LOG_DIR / "coverage_summary.txt").write_text("NO_COVERAGE_DAT\n")

    print(f"[{stamp()}] overall_rc={rc_sim}")
    return rc_sim


if __name__ == "__main__":
    sys.exit(main())
