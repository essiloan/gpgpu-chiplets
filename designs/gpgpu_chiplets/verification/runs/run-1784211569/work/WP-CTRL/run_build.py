#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-CTRL Verilator build+sim driver (verif_iteration=3, run-1784211569).

Builds and simulates four TB suites (csr / sec / tap / dft) with Verilator 5.050.
Uses gcc-toolset-13 + --timing -CFLAGS -fcoroutines (verilator_timing_gcc13_recipe).
Coverage instrumented with --coverage --coverage-line --coverage-toggle.
Coverage.dat written via +verilator+coverage+file+<path> ('+' separator, not '=').

Each suite writes its own sim log; coverage dats are merged at the end.
Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END + VERILATOR_RUN_COMPLETE + exit:<rc>.
Captures real rc -- a crash/exit:139 is a FAIL even if BB markers said PASS.

Output files:
  logs/sim_csr.log, sim_sec.log, sim_tap.log, sim_dft.log
  sim_work_*/coverage.dat  (per-suite)
  logs/coverage_summary.txt (merged)
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

# ---------------------------------------------------------------------------
# Absolute paths -- no relative paths allowed
# ---------------------------------------------------------------------------
BABEL_ROOT  = Path("/home/s8/Babel")
WORK_DIR    = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-CTRL"
SRC_DIR     = WORK_DIR / "src"
LOG_DIR     = WORK_DIR / "logs"

RTL_CTRL    = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl"
RTL_DFT     = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/dft"
RTL_MGMT    = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/mgmt"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

# ---------------------------------------------------------------------------
# Suite definitions: (suite_id, top_module, sv_sources)
# ---------------------------------------------------------------------------
SUITES = [
    (
        "csr",
        "tb_system_csr",
        [
            str(RTL_CTRL / "system_csr.sv"),
            str(SRC_DIR / "tb_system_csr.sv"),
        ],
    ),
    (
        "sec",
        "tb_security_policy",
        [
            str(RTL_CTRL / "security_policy_agent.sv"),
            str(SRC_DIR / "tb_security_policy.sv"),
        ],
    ),
    (
        "tap",
        "tb_jtag_tap",
        [
            str(SRC_DIR / "cbb_sync_2ff.sv"),
            str(SRC_DIR / "cbb_async_fifo_gray.sv"),
            str(RTL_MGMT / "jtag_tap_debug_gateway.sv"),
            str(SRC_DIR / "tb_jtag_tap.sv"),
        ],
    ),
    (
        "dft",
        "tb_dft_lifecycle",
        [
            str(RTL_DFT / "dft_scan_mbist_controller.sv"),
            str(SRC_DIR / "tb_dft_lifecycle.sv"),
        ],
    ),
    (
        "fifo",
        "tb_cbb_fifo",
        [
            str(SRC_DIR / "cbb_async_fifo_gray.sv"),
            str(SRC_DIR / "tb_cbb_fifo.sv"),
        ],
    ),
]


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: "list[str]", env: dict, cwd: str, log_path: Path,
            timeout_s: int = 600, label: str = "") -> int:
    """Run a command, tee stdout+stderr to log_path, return rc."""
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
    """Return os.environ enriched with gcc-toolset-13 paths."""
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
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH",
                         "INFOPATH", "PCP_DIR"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; using default GCC (may fail --timing)")
    return env


def verilator_version(env: dict) -> str:
    try:
        r = subprocess.run([str(VERILATOR_BIN), "--version"],
                           capture_output=True, text=True, env=env, timeout=10)
        return r.stdout.strip().split("\n")[0]
    except Exception as exc:
        return f"unknown ({exc})"


def build_suite(suite_id: str, top: str, sources: "list[str]", env: dict) -> int:
    """Run verilator --binary --timing --coverage for one suite; return rc."""
    obj_dir = WORK_DIR / f"sim_work_{suite_id}" / "obj_dir"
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
        "--top-module", top,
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
    ]
    argv += sources

    log_path = LOG_DIR / f"verilator_build_{suite_id}.log"
    rc = run_cmd(argv, env=env, cwd=str(WORK_DIR / f"sim_work_{suite_id}"),
                 log_path=log_path, timeout_s=600, label=f"build_{suite_id}")
    return rc


def sim_suite(suite_id: str, top: str, env: dict) -> int:
    """Run the compiled binary for one suite; return rc."""
    obj_dir = WORK_DIR / f"sim_work_{suite_id}" / "obj_dir"
    sim_bin = obj_dir / f"V{top}"
    if not sim_bin.is_file():
        print(f"[{stamp()}] ERROR: sim binary not found: {sim_bin}")
        return 1

    cov_dat = WORK_DIR / f"sim_work_{suite_id}" / "coverage.dat"
    # Use '+' separator (not '=') per verilator_timing_gcc13_recipe
    argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
    log_path = LOG_DIR / f"sim_{suite_id}.log"

    rc = run_cmd(argv, env=env, cwd=str(WORK_DIR / f"sim_work_{suite_id}"),
                 log_path=log_path, timeout_s=300, label=f"sim_{suite_id}")

    # Append markers that parse_verilator.py expects
    with open(str(log_path), "a") as flog:
        flog.write(f"\nVERILATOR_RUN_COMPLETE\n")
        flog.write(f"exit:{rc}\n")

    return rc


def merge_coverage(env: dict) -> int:
    """Merge per-suite coverage.dat files and produce a summary."""
    dat_files = []
    for suite_id, _, _ in SUITES:
        cov = WORK_DIR / f"sim_work_{suite_id}" / "coverage.dat"
        if cov.is_file():
            dat_files.append(str(cov))

    if not dat_files:
        print(f"[{stamp()}] WARNING: no coverage.dat files found; skipping merge")
        return 0

    merged_dat = WORK_DIR / "sim_work" / "coverage.dat"
    merged_dat.parent.mkdir(parents=True, exist_ok=True)

    # First merge into one file
    argv_merge = [str(VER_COV_BIN), "--write", str(merged_dat)] + dat_files
    rc = run_cmd(argv_merge, env=env, cwd=str(WORK_DIR),
                 log_path=LOG_DIR / "coverage_merge.log",
                 timeout_s=60, label="coverage_merge")
    if rc != 0:
        print(f"[{stamp()}] WARNING: coverage merge rc={rc}; using first suite dat for summary")
        merged_dat = WORK_DIR / "sim_work_csr" / "coverage.dat"
        if not merged_dat.is_file():
            return rc

    # Generate summary report
    argv_summary = [str(VER_COV_BIN), str(merged_dat)]
    rc2 = run_cmd(argv_summary, env=env, cwd=str(WORK_DIR),
                  log_path=LOG_DIR / "coverage_summary.txt",
                  timeout_s=60, label="coverage_summary")
    return rc2


def main() -> int:
    ap = argparse.ArgumentParser(
        description="WP-CTRL Verilator build+sim driver (run-1784211569)")
    ap.add_argument("--build-only", action="store_true")
    ap.add_argument("--sim-only",   action="store_true")
    ap.add_argument("--no-cov",     action="store_true")
    ap.add_argument("--suite",      default="all",
                    help="Run only one suite: csr|sec|tap|dft|all")
    args = ap.parse_args()

    LOG_DIR.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()
    print(f"[{stamp()}] Verilator: {verilator_version(env)}")

    suites_to_run = SUITES if args.suite == "all" else [
        s for s in SUITES if s[0] == args.suite]
    if not suites_to_run:
        print(f"[{stamp()}] ERROR: unknown suite {args.suite!r}")
        return 1

    overall_rc = 0

    # Build phase
    if not args.sim_only:
        for suite_id, top, sources in suites_to_run:
            rc = build_suite(suite_id, top, sources, env)
            if rc != 0:
                print(f"[{stamp()}] BUILD FAILED for suite={suite_id} rc={rc}")
                overall_rc = rc
                # Continue to other suites so we get as many build results as possible

    if args.build_only:
        print(f"[{stamp()}] --build-only: done overall_rc={overall_rc}")
        return overall_rc

    # Sim phase
    for suite_id, top, _ in suites_to_run:
        sim_bin = WORK_DIR / f"sim_work_{suite_id}" / "obj_dir" / f"V{top}"
        if not sim_bin.is_file():
            print(f"[{stamp()}] SKIP sim_{suite_id}: binary not found (build failed?)")
            overall_rc = max(overall_rc, 1)
            continue
        rc = sim_suite(suite_id, top, env)
        if rc != 0:
            print(f"[{stamp()}] SIM FAILED for suite={suite_id} rc={rc}")
            overall_rc = max(overall_rc, rc)

    # Coverage merge
    if not args.no_cov:
        merge_coverage(env)

    print(f"[{stamp()}] overall_rc={overall_rc}")
    return overall_rc


if __name__ == "__main__":
    sys.exit(main())
