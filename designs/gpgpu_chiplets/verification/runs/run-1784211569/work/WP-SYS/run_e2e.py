#!/home/s8/Babel/.venv/bin/python
"""run_e2e.py — WP-SYS Verilator build+sim driver (run-1784211569).
Coverage: --coverage --coverage-line --coverage-toggle.
TB: tb_wp_sys_e2e_cov.sv (6 E2E scenarios).
Coverage.dat written via Verilator VerilatedCov on $finish.
"""
from __future__ import annotations
import os, subprocess, sys, time
from pathlib import Path

WORK      = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-SYS")
SRC       = WORK / "src"
SIM_WORK  = WORK / "sim_work_e2e"
LOGS      = WORK / "logs"
RTL_DRAM  = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/dram")
RTL_CTRL  = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl")
RTL_GPU_STUB_PRIOR = Path(
    "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-COMPUTE/src/gpu_stub.sv"
)

VERILATOR   = "/home/s8/.local/bin/verilator"
VER_COV     = "/home/s8/.local/bin/verilator_coverage"
GCC13_ENABLE = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "tb_wp_sys_e2e_cov"
SIM_BIN    = SIM_WORK / "obj_dir" / f"V{TOP_MODULE}"


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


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
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX"):
                    env[k] = v
    return env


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
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc


def main() -> int:
    SIM_WORK.mkdir(parents=True, exist_ok=True)
    LOGS.mkdir(parents=True, exist_ok=True)
    obj_dir = SIM_WORK / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()

    sv_sources = [
        str(RTL_DRAM / "dram_stack_controller.sv"),
        str(RTL_DRAM / "dram_stack_blackbox.sv"),
        str(RTL_GPU_STUB_PRIOR),
        str(RTL_CTRL / "gpgpu_subsystem_wrapper.sv"),
        str(SRC / "tb_wp_sys_e2e_cov.sv"),
    ]

    build_argv = [
        VERILATOR, "--binary", "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", TOP_MODULE,
        "--build-jobs", "8",
        "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
        "-Wno-TIMESCALEMOD", "-Wno-MULTIDRIVEN", "-Wno-CASEINCOMPLETE",
        "-Wno-INITIALDLY", "-Wno-SYNCASYNCNET",
    ] + sv_sources

    rc_build = run_cmd(build_argv, env=env, cwd=str(SIM_WORK),
                       log_path=LOGS / "verilator_build.log",
                       timeout_s=600, label="e2e_build")
    if rc_build != 0:
        print(f"[{stamp()}] E2E BUILD FAILED rc={rc_build}")
        return rc_build

    # Sim — binary run from SIM_WORK so coverage.dat lands there
    sim_argv = [str(SIM_BIN)]
    rc_sim = run_cmd(sim_argv, env=env, cwd=str(SIM_WORK),
                     log_path=LOGS / "sim.log",
                     timeout_s=600, label="e2e_sim")

    with open(LOGS / "sim.log", "a") as f:
        f.write(f"\nexit:{rc_sim}\n")

    # Coverage summary
    cov_dat = SIM_WORK / "coverage.dat"
    if cov_dat.exists() and cov_dat.stat().st_size > 0:
        run_cmd([VER_COV, str(cov_dat)], env=env, cwd=str(SIM_WORK),
                log_path=LOGS / "coverage_summary.txt",
                timeout_s=60, label="coverage")
    else:
        (LOGS / "coverage_summary.txt").write_text("NO_COVERAGE_DAT\n")

    print(f"[{stamp()}] E2E sim rc={rc_sim}")
    return rc_sim


if __name__ == "__main__":
    sys.exit(main())
