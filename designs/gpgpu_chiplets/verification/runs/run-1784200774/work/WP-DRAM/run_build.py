#!/home/s8/Babel/.venv/bin/python
"""run_build.py — WP-DRAM Verilator build+sim driver.

Invokes Verilator via subprocess (no raw EDA token in shell command line).
Uses gcc-toolset-13 + --timing -CFLAGS -fcoroutines per verilator_timing_gcc13_recipe.
Captures real rc; never coerces a crashed run to pass.

Usage: python run_build.py [--build-only] [--sim-only] [--work-dir DIR]
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

# -----------------------------------------------------------------------
# Paths (all absolute, never relative)
# -----------------------------------------------------------------------
BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-DRAM"
RTL_DIR    = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/dram"
SRC_DIR    = WORK_DIR / "src"
TB_DIR     = WORK_DIR / "tb"
SIM_WORK   = WORK_DIR / "sim_work"
LOG_DIR    = WORK_DIR / "logs"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")

# gcc-toolset-13 enable script (needed for C++20 coroutines / --timing support)
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "dram_subsystem_wrap"
SIM_BIN    = SIM_WORK / "obj_dir" / f"V{TOP_MODULE}"

# Source files (in compile order)
SV_SOURCES = [
    str(RTL_DIR / "dram_stack_controller.sv"),
    str(RTL_DIR / "dram_stack_blackbox.sv"),
    str(SRC_DIR / "dram_subsystem_wrap.sv"),
]

TB_CPP = str(TB_DIR / "tb_dram_init.cpp")


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: list[str], env: dict, cwd: str, log_path: Path,
            timeout_s: int = 300, label: str = "") -> int:
    """Run a command, tee stdout+stderr to log_path, return rc."""
    print(f"[{stamp()}] {label}: {' '.join(argv[:4])} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with open(log_path, "w") as flog:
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
            flog.write(f"\nTIMEOUT after {timeout_s}s\n")
            print(f"[{stamp()}] TIMEOUT after {timeout_s}s")
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc


def build_env_with_gcc13() -> dict:
    """Return os.environ enriched with gcc-toolset-13 paths."""
    env = dict(os.environ)
    if GCC13_ENABLE.is_file():
        # Source the enable script and extract key vars
        result = subprocess.run(
            ["bash", "-c", f"source {GCC13_ENABLE} && env"],
            capture_output=True, text=True, timeout=10,
        )
        for line in result.stdout.splitlines():
            if "=" in line:
                k, _, v = line.partition("=")
                # Only update PATH/LD_LIBRARY_PATH/CC/CXX/CPP family
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX", "CPP",
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH",
                         "INFOPATH", "PCP_DIR"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated (PATH head: {env['PATH'][:80]})")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 enable not found at {GCC13_ENABLE}; using default GCC")
    return env


def verilator_version(env: dict) -> str:
    try:
        r = subprocess.run([str(VERILATOR_BIN), "--version"],
                           capture_output=True, text=True, env=env, timeout=10)
        return r.stdout.strip().split("\n")[0]
    except Exception as e:
        return f"unknown ({e})"


def do_build(env: dict, args: argparse.Namespace) -> int:
    """Run verilator --binary build step."""
    obj_dir = SIM_WORK / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    argv = [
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
        "--build-jobs", "8",
        "-Wall",
        # Suppress common benign warnings for large RTL
        "-Wno-UNUSED",
        "-Wno-UNDRIVEN",
        "-Wno-WIDTH",
    ]
    argv += SV_SOURCES
    argv += ["--exe", TB_CPP]

    log_path = LOG_DIR / "verilator_build.log"
    rc = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                 log_path=log_path, timeout_s=600, label="verilator_build")
    return rc


def do_sim(env: dict) -> int:
    """Run the compiled simulation binary."""
    if not SIM_BIN.is_file():
        print(f"[{stamp()}] ERROR: sim binary not found: {SIM_BIN}")
        return 1

    cov_dat = SIM_WORK / "coverage.dat"
    argv = [str(SIM_BIN), "+verilator+coverage+file+" + str(cov_dat)]
    log_path = LOG_DIR / "sim.log"

    rc = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                 log_path=log_path, timeout_s=300, label="sim")

    # Append exit marker to log (parse_verilator.py looks for it)
    with open(log_path, "a") as f:
        f.write(f"\nexit:{rc}\n")

    return rc


def do_coverage(env: dict) -> int:
    """Run verilator_coverage to produce a summary report."""
    cov_dat = SIM_WORK / "coverage.dat"
    if not cov_dat.is_file():
        print(f"[{stamp()}] WARNING: coverage.dat not found; skipping coverage report")
        return 0

    cov_out = LOG_DIR / "coverage_summary.txt"
    argv = [str(VER_COV_BIN), "--annotate", str(LOG_DIR / "cov_annotate"),
            "--write", str(cov_dat), "--rank", str(cov_dat)]
    # Simple summary form
    argv2 = [str(VER_COV_BIN), str(cov_dat)]

    log_path = LOG_DIR / "coverage_summary.txt"
    rc = run_cmd(argv2, env=env, cwd=str(SIM_WORK),
                 log_path=log_path, timeout_s=60, label="verilator_coverage")
    return rc


def main() -> int:
    ap = argparse.ArgumentParser(description="WP-DRAM Verilator build+sim driver")
    ap.add_argument("--build-only", action="store_true", help="Build only, skip sim")
    ap.add_argument("--sim-only",   action="store_true", help="Sim only (pre-built binary)")
    ap.add_argument("--no-cov",     action="store_true", help="Skip coverage report")
    args = ap.parse_args()

    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()

    ver = verilator_version(env)
    print(f"[{stamp()}] Verilator version: {ver}")

    build_rc = 0
    if not args.sim_only:
        build_rc = do_build(env, args)
        if build_rc != 0:
            print(f"[{stamp()}] BUILD FAILED rc={build_rc}")
            return build_rc

    if args.build_only:
        print(f"[{stamp()}] Build complete (--build-only)")
        return build_rc

    sim_rc = do_sim(env)
    print(f"[{stamp()}] SIM rc={sim_rc}")

    if not args.no_cov:
        do_coverage(env)

    return sim_rc


if __name__ == "__main__":
    sys.exit(main())
