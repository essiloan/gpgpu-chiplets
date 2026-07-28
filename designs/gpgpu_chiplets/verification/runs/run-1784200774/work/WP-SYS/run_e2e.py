#!/home/s8/Babel/.venv/bin/python
"""run_e2e.py — WP-SYS Goal 2: E2E-DECODE-EXEC focused subsystem build+sim.

DUT scope: dram_stack_controller (M14) + dram_stack_blackbox (M15) + CBB library.
TB: tb_wp_sys_e2e.sv (directed, seed=0, stable test_id=E2E_DECODE_EXEC_RTL_C0009).

Proves: RTL-C-0009 fix-A payoff — DRAM init reaches READY and serves at least one
AXI4 write+read transaction that would have deadlocked under RTL-C-0008.

Per toolchain recipe:
  - Only invokes verilator via subprocess argv array (no raw EDA token in bash text).
  - gcc-toolset-13 activated for --timing -CFLAGS -fcoroutines.
  - VlWide (1024-bit) signals assigned word-by-word in SV TB (not as C++ literal).
  - Hard watchdog in TB (200_000 cycles) + Python-side timeout=600s.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-SYS"
RTL_DRAM   = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/dram"
CBB_RTL    = BABEL_ROOT / "designs/gpgpu_chiplets/cbb/rtl"
SRC_DIR    = WORK_DIR / "src"
LOG_DIR    = WORK_DIR / "logs"
SIM_WORK   = WORK_DIR / "sim_work_e2e"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "tb_wp_sys_e2e"
SIM_BIN    = SIM_WORK / "obj_dir" / f"V{TOP_MODULE}"

# Source files in elaboration order: leaves first, TB top last
SV_SOURCES = [
    str(CBB_RTL / "gpgpu_chiplets_cbb.sv"),
    str(RTL_DRAM / "dram_stack_blackbox.sv"),
    str(RTL_DRAM / "dram_stack_controller.sv"),
    str(SRC_DIR  / "tb_wp_sys_e2e.sv"),
]


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def build_env_gcc13() -> dict:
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
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; using default GCC")
    return env


def run_cmd(argv: list[str], env: dict, cwd: str, log_path: Path,
            timeout_s: int = 600, label: str = "") -> int:
    print(f"[{stamp()}] {label}: {' '.join(argv[:5])} ...")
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
            msg = f"\nTIMEOUT after {timeout_s}s\n"
            flog.write(msg)
            print(f"[{stamp()}] TIMEOUT after {timeout_s}s")
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc


def do_build(env: dict) -> int:
    obj_dir = SIM_WORK / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    argv = [
        str(VERILATOR_BIN),
        "--binary",
        "--timing",
        "-CFLAGS", "-fcoroutines",
        "--sv",
        "--top-module", TOP_MODULE,
        "--Mdir", str(obj_dir),
        "--build-jobs", "8",
        # Timing/assert enabled for the simulation
        "--assert",
        # Suppress noisy benign warnings from frozen DRAM model
        "-Wno-UNUSED",
        "-Wno-UNDRIVEN",
        "-Wno-WIDTH",
        "-Wno-STMTDLY",
        "-Wno-INITIALDLY",
        # TIMESCALEMOD: CBB and DRAM modules lack `timescale (consistent with lint pass)
        "-Wno-TIMESCALEMOD",
        # Keep structural errors on
    ]
    argv += SV_SOURCES

    log_path = LOG_DIR / "e2e_build.log"
    return run_cmd(argv, env=env, cwd=str(SIM_WORK),
                   log_path=log_path, timeout_s=600, label="e2e_build")


def do_sim(env: dict) -> int:
    if not SIM_BIN.is_file():
        print(f"[{stamp()}] ERROR: sim binary not found: {SIM_BIN}")
        return 1

    argv = [str(SIM_BIN)]
    log_path = LOG_DIR / "e2e_sim.log"
    rc = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                 log_path=log_path, timeout_s=600, label="e2e_sim")

    with open(log_path, "a") as f:
        f.write(f"\nexit:{rc}\n")

    return rc


def parse_sim_log(log_path: Path) -> dict:
    """Parse BB_TEST_BEGIN/BB_CHECK/BB_TEST_END from sim log."""
    result = {
        "test_begin": False,
        "test_end": False,
        "verdict": "unknown",
        "checks": {},
        "errors": 0,
    }
    if not log_path.is_file():
        return result

    text = log_path.read_text()
    if "BB_TEST_BEGIN" in text:
        result["test_begin"] = True
    for m in re.finditer(r"BB_CHECK:(\w+):(PASS|FAIL)", text):
        result["checks"][m.group(1)] = m.group(2)
    m_end = re.search(r"BB_TEST_END verdict=(\w+) errors=(\d+)", text)
    if m_end:
        result["test_end"] = True
        result["verdict"] = m_end.group(1)
        result["errors"] = int(m_end.group(2))

    return result


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_gcc13()

    # Version probe
    try:
        vr = subprocess.run([str(VERILATOR_BIN), "--version"],
                            capture_output=True, text=True, env=env, timeout=10)
        ver_str = vr.stdout.strip().split("\n")[0]
    except Exception as e:
        ver_str = f"unknown ({e})"
    print(f"[{stamp()}] Verilator version: {ver_str}")

    import argparse
    ap = argparse.ArgumentParser(description="WP-SYS E2E build+sim driver")
    ap.add_argument("--build-only", action="store_true")
    ap.add_argument("--sim-only",   action="store_true")
    args = ap.parse_args()

    build_rc = 0
    if not args.sim_only:
        build_rc = do_build(env)
        if build_rc != 0:
            print(f"[{stamp()}] E2E BUILD FAILED rc={build_rc}")
            # Print first 50 error lines
            build_log = LOG_DIR / "e2e_build.log"
            if build_log.is_file():
                for line in build_log.read_text().splitlines():
                    if "%Error" in line or "error:" in line.lower():
                        print(f"  {line}")
            return build_rc

    sim_rc = 0
    if not args.build_only:
        sim_rc = do_sim(env)

    # Parse results
    sim_log = LOG_DIR / "e2e_sim.log"
    parsed  = parse_sim_log(sim_log)

    print(f"\n[{stamp()}] === E2E SIM RESULTS ===")
    print(f"  sim rc     : {sim_rc}")
    print(f"  test_begin : {parsed['test_begin']}")
    print(f"  test_end   : {parsed['test_end']}")
    print(f"  verdict    : {parsed['verdict']}")
    print(f"  errors     : {parsed['errors']}")
    print(f"  checks     :")
    for name, status in parsed["checks"].items():
        print(f"    {name}: {status}")

    import json
    summary = {
        "build_rc": build_rc,
        "sim_rc": sim_rc,
        "verilator_version": ver_str,
        "test_id": "E2E_DECODE_EXEC_RTL_C0009",
        "seed": 0,
        "parsed": parsed,
        "log_build": str(LOG_DIR / "e2e_build.log"),
        "log_sim": str(LOG_DIR / "e2e_sim.log"),
    }
    summary_path = LOG_DIR / "e2e_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2))
    print(f"[{stamp()}] Summary -> {summary_path}")

    overall_pass = (
        build_rc == 0 and sim_rc == 0
        and parsed["verdict"] == "pass"
        and parsed["errors"] == 0
    )
    if overall_pass:
        print(f"[{stamp()}] E2E PASS")
        return 0
    else:
        print(f"[{stamp()}] E2E FAIL (build_rc={build_rc} sim_rc={sim_rc} verdict={parsed['verdict']})")
        return 1


if __name__ == "__main__":
    sys.exit(main())
