#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-LINK Verilator build+sim driver (run-1784392043 / RTL-C-0016).

DUT A: hipi_endpoint      (M11)  TB: tb_hipi_endpoint.sv
DUT B: hipi_mem_cdc_bridge (M12)  TB: tb_hipi_mem_cdc_bridge.sv
Coverage: --coverage --coverage-line --coverage-toggle.
RTL-C-0016: hipi_endpoint.sv and hipi_mem_cdc_bridge.sv unchanged vs RTL-C-0015;
            RTL-C-0016 critical closures (write-dispatch / autonomous-response /
            tag-uniqueness) live in WP-DRAM and are NOT exercised here.

Output files (per DUT):
  logs/<tb>_verilator_build.log
  logs/<tb>_sim.log
  sim_work/<tb>_obj_dir/
  logs/<tb>_coverage_summary.txt
"""
from __future__ import annotations

import hashlib
import os
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784392043/packages/WP-LINK"
SRC_DIR    = WORK_DIR / "src"
LOG_DIR    = WORK_DIR / "logs"
SIM_WORK   = WORK_DIR / "sim_work"

# RTL is read straight from the design tree (frozen; byte-unchanged in this WP scope)
RTL_IO = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/io"

VERILATOR_BIN = Path("/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

CANDIDATE_ID = "RTL-C-0016"
RUN_TAG      = "run-1784392043"
PACKAGE_ID   = "WP-LINK"
VERIF_CANDIDATE_ID = "VER-C-RTL-C-0016"


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 900, label: str = "") -> int:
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
            flog.write(f"\nTIMEOUT after {timeout_s}s\n")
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
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; --timing may fail")
    return env


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with open(str(path), "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def build_and_sim(rtl_file: str, tb_file: str, top: str, tag: str, env: dict) -> dict:
    """Build+sim one DUT/TB pair; return dict with rc/paths/digests."""
    rtl_path = RTL_IO / rtl_file
    tb_path  = SRC_DIR / tb_file
    obj_dir  = SIM_WORK / f"{top}_obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    for f in [rtl_path, tb_path]:
        if not f.is_file():
            print(f"[{stamp()}] ERROR: required file not found: {f}")
            return {"build_rc": 1, "sim_rc": None, "tag": tag}

    sv_sources = [str(rtl_path), str(tb_path)]

    build_argv = [
        str(VERILATOR_BIN),
        "--binary", "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert", "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", top,
        "--build-jobs", "4",
        "-Wall",
        "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
        "-Wno-MULTIDRIVEN", "-Wno-TIMESCALEMOD", "-Wno-INITIALDLY",
        "-Wno-SYNCASYNCNET", "-Wno-CASEINCOMPLETE", "-Wno-ENUMVALUE",
        "-Wno-PINMISSING", "-Wno-IMPLICIT", "-Wno-LITENDIAN",
        "-Wno-DECLFILENAME",
    ] + sv_sources

    build_log = LOG_DIR / f"{tag}_verilator_build.log"
    rc_build  = run_cmd(build_argv, env=env, cwd=str(SIM_WORK),
                        log_path=build_log, timeout_s=900,
                        label=f"build-{tag}")
    if rc_build != 0:
        return {"build_rc": rc_build, "sim_rc": None, "tag": tag,
                "build_log": str(build_log),
                "rtl_sha256": sha256_of(rtl_path),
                "tb_sha256":  sha256_of(tb_path)}

    cov_dat  = SIM_WORK / f"{tag}_coverage.dat"
    sim_bin  = obj_dir / f"V{top}"
    sim_argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
    sim_log  = LOG_DIR / f"{tag}_sim.log"
    rc_sim   = run_cmd(sim_argv, env=env, cwd=str(SIM_WORK),
                       log_path=sim_log, timeout_s=600,
                       label=f"sim-{tag}")

    with open(str(sim_log), "a") as flog:
        flog.write(f"\nVERILATOR_RUN_COMPLETE\nexit:{rc_sim}\n")

    cov_summary_path = LOG_DIR / f"{tag}_coverage_summary.txt"
    if cov_dat.is_file() and cov_dat.stat().st_size > 0:
        run_cmd([str(VER_COV_BIN), str(cov_dat)], env=env, cwd=str(SIM_WORK),
                log_path=cov_summary_path, timeout_s=60,
                label=f"coverage_summary-{tag}")
    else:
        cov_summary_path.write_text("NO_COVERAGE_DAT\n")

    return {
        "tag":         tag,
        "build_rc":    rc_build,
        "sim_rc":      rc_sim,
        "build_log":   str(build_log),
        "sim_log":     str(sim_log),
        "cov_summary": str(cov_summary_path),
        "cov_dat":     str(cov_dat) if cov_dat.is_file() else None,
        "rtl_sha256":  sha256_of(rtl_path),
        "tb_sha256":   sha256_of(tb_path),
    }


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)
    env = build_env_with_gcc13()

    results = []
    r1 = build_and_sim("hipi_endpoint.sv",
                       "tb_hipi_endpoint.sv",
                       "tb_hipi_endpoint",
                       "tb_hipi_endpoint", env)
    results.append(r1)

    r2 = build_and_sim("hipi_mem_cdc_bridge.sv",
                       "tb_hipi_mem_cdc_bridge.sv",
                       "tb_hipi_mem_cdc_bridge",
                       "tb_hipi_mem_cdc_bridge", env)
    results.append(r2)

    overall = 0
    for r in results:
        if r["build_rc"] != 0 or r["sim_rc"] != 0:
            overall = 1
    print(f"[{stamp()}] overall_rc={overall}")
    return overall


if __name__ == "__main__":
    sys.exit(main())
