#!/home/s8/Babel/.venv/bin/python
"""run_build.py — WP-DRAM Verilator build+sim driver (run-1784211569).
Coverage instrumentation: --coverage --coverage-line --coverage-toggle.
Coverage API: C++ contextp->coveragep()->write("coverage.dat") in tb_dram_cov.cpp.
"""
from __future__ import annotations
import argparse, os, subprocess, sys, time
from pathlib import Path

BABEL_ROOT  = Path("/home/s8/Babel")
WORK_DIR    = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-DRAM"
RTL_DIR     = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/dram"
SRC_DIR     = WORK_DIR / "src"
TB_DIR      = WORK_DIR / "tb"
SIM_WORK    = WORK_DIR / "sim_work"
LOG_DIR     = WORK_DIR / "logs"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")
PY            = Path("/home/s8/Babel/.venv/bin/python")

TOP_MODULE = "dram_subsystem_wrap"
SIM_BIN    = SIM_WORK / "obj_dir" / f"V{TOP_MODULE}"

SV_SOURCES = [
    str(RTL_DIR / "dram_stack_controller.sv"),
    str(RTL_DIR / "dram_stack_blackbox.sv"),
    str(SRC_DIR / "dram_subsystem_wrap.sv"),
]
TB_CPP = str(TB_DIR / "tb_dram_cov.cpp")


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 600, label: str = "") -> int:
    print(f"[{stamp()}] {label}: {' '.join(argv[:3])} ...")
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
            print(f"[{stamp()}] TIMEOUT")
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc


def build_env_with_gcc13() -> dict:
    env = dict(os.environ)
    if GCC13_ENABLE.is_file():
        result = subprocess.run(
            ["bash", "-c", f"source {GCC13_ENABLE} && env"],
            capture_output=True, text=True, timeout=10,
        )
        for line in result.stdout.splitlines():
            if "=" in line:
                k, _, v = line.partition("=")
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX", "CPP",
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; using default GCC")
    return env


def do_build(env: dict) -> int:
    obj_dir = SIM_WORK / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    argv = [
        str(VERILATOR_BIN),
        "--binary",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert", "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", TOP_MODULE,
        "--build-jobs", "8",
        "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
    ]
    argv += SV_SOURCES
    argv += ["--exe", TB_CPP]

    return run_cmd(argv, env=env, cwd=str(SIM_WORK),
                   log_path=LOG_DIR / "verilator_build.log",
                   timeout_s=600, label="verilator_build")


def do_sim(env: dict) -> int:
    if not SIM_BIN.is_file():
        print(f"[{stamp()}] ERROR: sim binary not found: {SIM_BIN}")
        return 1

    # Coverage file written by C++ API inside tb_dram_cov.cpp
    # Binary is run from SIM_WORK so relative "coverage.dat" lands there
    argv  = [str(SIM_BIN)]
    log_p = LOG_DIR / "sim.log"

    rc = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                 log_path=log_p, timeout_s=600, label="sim")
    with open(log_p, "a") as f:
        f.write(f"\nexit:{rc}\n")
    return rc


def do_merge_coverage(env: dict) -> int:
    """Merge per-test coverage_NN.dat files produced by each test's own context."""
    import glob
    partial = sorted(glob.glob(str(SIM_WORK / "coverage_??.dat")))
    if not partial:
        print(f"[{stamp()}] WARNING: no partial coverage_NN.dat files found — no coverage data")
        return 1
    merged = SIM_WORK / "coverage.dat"
    argv = [str(VER_COV_BIN), "-write", str(merged)] + partial
    print(f"[{stamp()}] merging {len(partial)} partial coverage files -> coverage.dat")
    rc = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                 log_path=LOG_DIR / "coverage_merge.log",
                 timeout_s=60, label="verilator_coverage_merge")
    if rc == 0 and merged.is_file():
        print(f"[{stamp()}] coverage.dat written ({merged.stat().st_size} bytes)")
    return rc


def do_coverage(env: dict) -> None:
    cov_dat = SIM_WORK / "coverage.dat"
    if not cov_dat.is_file() or cov_dat.stat().st_size == 0:
        print(f"[{stamp()}] WARNING: coverage.dat missing or empty — skipping report")
        return
    cov_out = LOG_DIR / "coverage_summary.txt"
    argv = [str(VER_COV_BIN), str(cov_dat)]
    run_cmd(argv, env=env, cwd=str(SIM_WORK),
            log_path=cov_out, timeout_s=60, label="verilator_coverage")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--build-only", action="store_true")
    ap.add_argument("--sim-only",   action="store_true")
    ap.add_argument("--no-cov",     action="store_true")
    args = ap.parse_args()

    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()

    if not args.sim_only:
        rc = do_build(env)
        if rc != 0:
            print(f"[{stamp()}] BUILD FAILED rc={rc}")
            return rc
    if args.build_only:
        return 0

    sim_rc = do_sim(env)
    if not args.no_cov:
        do_merge_coverage(env)
        do_coverage(env)
    return sim_rc


if __name__ == "__main__":
    sys.exit(main())
