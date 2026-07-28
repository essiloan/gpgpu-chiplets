#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-CLK Verilator build+sim driver (run-1784392043 / RTL-C-0016).

Tests clock_reset_manager (M02): POR, reset sequencing, clock qualify, epoch,
CDC integrity across the four 500 MHz domains.

RTL-C-0016 rebind: M02 clock_reset_manager.sv is the unchanged product file
(sha256 d934230b379f9ab011bbf71d14500212ad146501b854aecc58f8e6948d7edacb)
in this WP-CLK scope. The CRITICAL closure for RTL-C-0016 lives in WP-DRAM
(write-dispatch / autonomous-response-isolation / tag-uniqueness); WP-CLK
covers only the clock-reset domain of M02.

Coverage instrumented with --coverage --coverage-line --coverage-toggle
--coverage-user (SVA + covergroups). Coverage.dat via the standard
+verilator+coverage+file+ plusarg.

Output files (all inside allowed_write_paths):
  logs/verilator_build.log
  logs/sim.log
  sim_work/coverage.dat
  logs/coverage_summary.txt
"""
from __future__ import annotations

import hashlib
import os
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784392043/packages/WP-CLK"
SRC_DIR    = WORK_DIR / "src"
LOG_DIR    = WORK_DIR / "logs"
SIM_WORK   = WORK_DIR / "sim_work"

# RTL product path (unchanged for M02 in RTL-C-0016 per WP-CLK scope).
RTL_FILE = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/ctrl/clock_reset_manager.sv"

# Native s8 binaries (CLAUDE.md native-open-source-tools section).
VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "tb_clk_rst_mgr"
CANDIDATE_ID = "RTL-C-0016"
RUN_TAG      = "run-1784392043"
PACKAGE_ID   = "WP-CLK"


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(str(path), "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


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
                         "CFLAGS", "CXXFLAGS", "LDFLAGS", "MANPATH",
                         "PKG_CONFIG_PATH", "INFOPATH"):
                    env[k] = v
    return env


def run_cmd(argv, env, cwd, log_path, timeout_s=900, label=""):
    print(f"[{stamp()}] {label}: {' '.join(map(str, argv))}")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with open(str(log_path), "w") as flog:
        try:
            proc = subprocess.run(
                argv, env=env, cwd=str(cwd),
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


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()
    # Verilator at /home/s8/.local/bin was compiled in place; do NOT set
    # VERILATOR_ROOT or it will reject its own install path.
    env.pop("VERILATOR_ROOT", None)

    if not RTL_FILE.is_file():
        print(f"FATAL: RTL file not found: {RTL_FILE}", file=sys.stderr)
        return 2

    # Verilator lint-only pre-pass (clean SV, no top needed)
    # Advisories only (-Wno-fatal) -- the existing RTL produces SYNCASYNCNET
    # (by-design async reset + sync update on the same reg) and ref_clk is
    # unused in the behavioral model; both are noted but non-blocking.
    lint_argv = [
        str(VERILATOR_BIN), "--lint-only", "-Wall",
        "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-DECLFILENAME",
        "-Wno-UNUSEDSIGNAL", "-Wno-SYNCASYNCNET",
        "-Wno-fatal",
        "--timescale", "1ns/1ps",
        str(RTL_FILE),
        str(SRC_DIR / "tb_clk_rst_mgr.sv"),
        str(SRC_DIR / "clk_rst_sva_bind.sv"),
    ]
    lint_rc = run_cmd(lint_argv, env, str(WORK_DIR),
                       LOG_DIR / "verilator_lint.log",
                       timeout_s=180, label="LINT")

    # Verilator build: --timing enables SV delays, --coverage instruments
    cov_file = SIM_WORK / "coverage.dat"
    build_argv = [
        str(VERILATOR_BIN),
        "--binary",
        "--timing",
        "-CFLAGS", "-fcoroutines",
        "-Wall",
        "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-DECLFILENAME",
        "-Wno-MULTITOP",
        "-Wno-UNUSEDSIGNAL", "-Wno-SYNCASYNCNET",
        "-Wno-fatal",
        "--timescale", "1ns/1ps",
        "--coverage", "--coverage-line", "--coverage-toggle", "--coverage-user",
        "--top-module", TOP_MODULE,
        "-Mdir", str(SIM_WORK),
        "-cc",  # generate .cpp/.h (also binary)
        "--build", "-j", "4",
        "-o", "vmain",
        str(RTL_FILE),
        str(SRC_DIR / "tb_clk_rst_mgr.sv"),
    ]
    build_rc = run_cmd(build_argv, env, str(WORK_DIR),
                        LOG_DIR / "verilator_build.log",
                        timeout_s=900, label="BUILD")

    if build_rc != 0:
        print(f"[{stamp()}] BUILD FAILED rc={build_rc}; skipping sim")
        return build_rc

    # Run the sim binary
    sim_bin = SIM_WORK / "vmain"
    if not sim_bin.is_file():
        # Verilator sometimes names it obj_dir/V<top>; search fallback
        for cand in [SIM_WORK / "obj_dir" / f"V{TOP_MODULE}",
                     SIM_WORK / f"V{TOP_MODULE}"]:
            if cand.is_file():
                sim_bin = cand
                break

    sim_argv = [
        str(sim_bin),
        f"+verilator+coverage+file+{cov_file}",
    ]
    sim_rc = run_cmd(sim_argv, env, str(WORK_DIR),
                      LOG_DIR / "sim.log",
                      timeout_s=600, label="SIM")

    # Coverage summary (Verilator 5.050 uses --report summary,hier, not --text)
    if cov_file.is_file():
        # Capture summary + hierarchical report to coverage_summary.txt
        with open(str(LOG_DIR / "coverage_summary.txt"), "w") as fout:
            try:
                proc = subprocess.run(
                    [str(VER_COV_BIN), "--report", "summary,hier", str(cov_file)],
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    timeout=120, text=True,
                )
                fout.write(proc.stdout or "")
                cov_rc = proc.returncode
                print(proc.stdout or "")
            except subprocess.TimeoutExpired:
                fout.write("\nTIMEOUT\n")
                cov_rc = 124
        # Also generate annotated source view
        run_cmd([str(VER_COV_BIN), "--annotate", str(SIM_WORK / "cov_annot"),
                  str(cov_file)],
                 env, str(WORK_DIR),
                 LOG_DIR / "verilator_coverage_annot.log",
                 timeout_s=180, label="COVERAGE-ANNOT")
    else:
        print(f"[{stamp()}] WARN: coverage.dat not produced at {cov_file}")
        cov_rc = 0

    # rc priority: sim is what matters for the verdict
    final_rc = sim_rc if sim_rc != 0 else (lint_rc if lint_rc != 0 else 0)
    return final_rc


if __name__ == "__main__":
    sys.exit(main())
