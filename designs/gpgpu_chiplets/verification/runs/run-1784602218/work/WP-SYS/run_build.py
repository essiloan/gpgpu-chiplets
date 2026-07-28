#!/home/s8/Babel/.venv/bin/python3
"""run_build.py -- WP-SYS Verilator build+sim driver (run-1784602218 / RTL-C-0018).

Builds and simulates the WP-SYS E2E + conservation testbench with Verilator
5.050 under the system-gpgpu-no-uvm profile. Uses gcc-toolset-13 + --timing
-CFLAGS -fcoroutines (verilator_timing_gcc13_recipe).

The frozen Ventus GPGPU core is excluded from this TB per profile
(EXC-FROZEN-GPGPU-CORE denominator exclusion): the TB instantiates M08
gpgpu_subsystem_wrapper + M14 dram_stack_controller + M15 dram_stack_blackbox
on the stub-side observation path, NOT the full gpgpu_chiplet_top.

Suite: WP-SYS-E2E-CONSERVATION
  Top:    tb_wp_sys_e2e
  RTL:    dram_stack_controller + dram_stack_blackbox + gpgpu_subsystem_wrapper
  TB:     tb_wp_sys_e2e.sv + wp_sys_conservation_sva.sv

Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END + VERILATOR_RUN_COMPLETE +
exit:<rc>. Captures real rc -- a crash/exit:139 is a FAIL even if BB markers
said PASS.

Output files:
  logs/verilator_build_e2e.log
  logs/sim_e2e.log
  sim_work_e2e/coverage.dat
  logs/coverage_summary.txt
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
BABEL_ROOT    = Path("/home/s8/Babel")
WORK_DIR      = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784602218/work/WP-SYS"
SRC_DIR       = WORK_DIR / "src"
LOG_DIR       = WORK_DIR / "logs"

# RTL candidate source root for RTL-C-0018
RTL_ROOT      = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0018/src/rtl"
RTL_DRAM      = RTL_ROOT / "dram"
RTL_CTRL      = RTL_ROOT / "ctrl"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

# Frozen GPGPU core source list (needed for gpgpu_subsystem_wrapper elaboration)
FROZEN_GPGPU_FILELIST = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/gpgpu/filelist.f"


def read_frozen_gpgpu_sources():
    """Read the frozen GPGPU core filelist and return absolute paths.

    The frozen core is INCLUDED in elaboration (the wrapper depends on it) but
    excluded from the coverage DENOMINATOR via the profile exclusion
    EXC-FROZEN-GPGPU-CORE (coverage closure belongs to bba-verif-coverage).
    """
    if not FROZEN_GPGPU_FILELIST.is_file():
        return []
    srcs = []
    base = FROZEN_GPGPU_FILELIST.parent
    with open(str(FROZEN_GPGPU_FILELIST)) as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            p = (base / line).resolve()
            if p.is_file():
                srcs.append(str(p))
    return srcs


# ---------------------------------------------------------------------------
# Suite definition: (suite_id, top_module, sv_sources)
#
# The frozen GPGPU core (285 sv files under rtl/gpgpu/**) is INCLUDED in
# elaboration because gpgpu_subsystem_wrapper instantiates `GPU u_gpu (...)`
# at line 613. It is excluded from the coverage DENOMINATOR via the profile
# exclusion EXC-FROZEN-GPGPU-CORE; coverage closure belongs to bba-verif-coverage.
# ---------------------------------------------------------------------------
FROZEN_CORE_SOURCES = read_frozen_gpgpu_sources()
FROZEN_CORE_TOP     = (BABEL_ROOT / "designs/gpgpu_chiplets/rtl/gpgpu/top/GPU.sv").resolve()
# Ensure GPU.sv (the top) is in the list (it may not be in filelist.f)
if str(FROZEN_CORE_TOP) not in FROZEN_CORE_SOURCES:
    FROZEN_CORE_SOURCES.append(str(FROZEN_CORE_TOP))

SUITES = [
    (
        "e2e",
        "tb_wp_sys_e2e",
        [
            # DRAM stack (write-self-completion carrier of RTL-C-0018)
            str(RTL_DRAM / "dram_stack_controller.sv"),
            str(RTL_DRAM / "dram_stack_blackbox.sv"),
            # M08 gpgpu_subsystem_wrapper (depends on frozen GPU top)
            str(RTL_CTRL / "gpgpu_subsystem_wrapper.sv"),
        ]
        + FROZEN_CORE_SOURCES
        + [
            # SVA conservation properties
            str(SRC_DIR / "wp_sys_conservation_sva.sv"),
            # Main TB
            str(SRC_DIR / "tb_wp_sys_e2e.sv"),
        ],
    ),
]


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: "list[str]", env: dict, cwd: str, log_path: Path,
            timeout_s: int = 900, label: str = "") -> int:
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
        "-Wno-PINMISSING",
        "-Wno-IMPLICIT",
        # Frozen GPGPU core emits thousands of PINCONNECTEMPTY (empty port
        # ties in the Chisel-generated code) and a handful of COVERIGN (FSM
        # coverage with CONCAT not supported). Both are outside our edit
        # scope; we silence them to keep the build green. (FROZEN_CORE_READ_ONLY.)
        "-Wno-PINCONNECTEMPTY",
        "-Wno-COVERIGN",
        # Other Chisel-emitted warnings observed in the frozen core
        "-Wno-UNOPTFLAT",
        "-Wno-ALWCOMBORDER",
        "-Wno-DECLFILENAME",
        "-Wno-EOFNEWLINE",
    ]
    argv += sources

    log_path = LOG_DIR / f"verilator_build_{suite_id}.log"
    rc = run_cmd(argv, env=env, cwd=str(WORK_DIR / f"sim_work_{suite_id}"),
                 log_path=log_path, timeout_s=900, label=f"build_{suite_id}")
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
                 log_path=log_path, timeout_s=600, label=f"sim_{suite_id}")

    # Append markers that parse_verilator.py expects
    with open(str(log_path), "a") as flog:
        flog.write(f"\nVERILATOR_RUN_COMPLETE\n")
        flog.write(f"exit:{rc}\n")

    return rc


def merge_coverage(env: dict) -> int:
    """Process coverage.dat and produce a summary."""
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

    # Single suite: just copy
    if len(dat_files) == 1:
        import shutil
        shutil.copy(dat_files[0], str(merged_dat))
    else:
        argv_merge = [str(VER_COV_BIN), "--write", str(merged_dat)] + dat_files
        rc = run_cmd(argv_merge, env=env, cwd=str(WORK_DIR),
                     log_path=LOG_DIR / "coverage_merge.log",
                     timeout_s=60, label="coverage_merge")
        if rc != 0:
            print(f"[{stamp()}] WARNING: coverage merge rc={rc}")

    # Generate summary report
    argv_summary = [str(VER_COV_BIN), str(merged_dat)]
    rc2 = run_cmd(argv_summary, env=env, cwd=str(WORK_DIR),
                  log_path=LOG_DIR / "coverage_summary.txt",
                  timeout_s=60, label="coverage_summary")
    return rc2


def main() -> int:
    ap = argparse.ArgumentParser(
        description="WP-SYS Verilator build+sim driver (run-1784602218 / RTL-C-0018)")
    ap.add_argument("--build-only", action="store_true")
    ap.add_argument("--sim-only",   action="store_true")
    ap.add_argument("--no-cov",     action="store_true")
    ap.add_argument("--suite",      default="all",
                    help="Run only one suite: e2e|all")
    args = ap.parse_args()

    LOG_DIR.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()
    print(f"[{stamp()}] Verilator: {verilator_version(env)}")
    print(f"[{stamp()}] WORK_DIR: {WORK_DIR}")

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
