#!/home/s8/Babel/.venv/bin/python
"""run_sim.py — WP-COMPUTE Verilator sim runner.

Builds and runs the M08 focused harness (doorbell FSM, 2-FF CDC, AXI id path).
Routes tool execution through subprocess (never raw shell token).
Requires: source /opt/rh/gcc-toolset-13/enable before invocation (for --timing / -fcoroutines).

Outputs:
  sim.log              : combined build+run log
  coverage_summary.txt : verilator_coverage summary
  dynamic_evidence.json: parse_verilator.py output
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import time
from pathlib import Path

WORK = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE")
SRC  = WORK / "src"
RUN  = WORK / "run"
OBJ  = RUN / "obj_dir"
COV  = RUN / "cov_work"
SIM_LOG    = RUN / "sim.log"
COV_SUMM   = RUN / "coverage_summary.txt"
DYN_EVID   = RUN / "dynamic_evidence.json"

VERILATOR   = "/home/s8/.local/bin/verilator"
VER_COV     = "/home/s8/.local/bin/verilator_coverage"
PARSE_SCRIPT = Path("/home/s8/Babel/.claude/scripts/verification/parse_verilator.py")
PY          = "/home/s8/Babel/.venv/bin/python"

FILE_LIST = SRC / "file_list.f"


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def run(cmd: list[str], log_fh, timeout_s: int = 300) -> int:
    """Run command, tee stdout+stderr to log_fh, return rc."""
    log_fh.write(f"\n--- CMD: {' '.join(cmd)} ---\n")
    log_fh.flush()
    try:
        proc = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout_s,
            text=True,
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


def main() -> int:
    RUN.mkdir(parents=True, exist_ok=True)
    OBJ.mkdir(parents=True, exist_ok=True)
    COV.mkdir(parents=True, exist_ok=True)

    with open(SIM_LOG, "w") as log:
        log.write(f"WP-COMPUTE sim run started at {time.strftime('%Y-%m-%dT%H:%M:%SZ')}\n")
        log.write(f"verilator_path={VERILATOR}\n")

        # ---- Build step ----
        build_cmd = [
            VERILATOR,
            "--cc", "--exe",
            "--binary",
            "--timing",
            "-CFLAGS", "-fcoroutines",
            "--coverage",
            "--coverage-line", "--coverage-toggle",
            "--top-module", "tb_wp_compute",
            "-sv",
            "-Wno-WIDTHTRUNC",
            "-Wno-WIDTHEXPAND",
            "-f", str(FILE_LIST),
            "--Mdir", str(OBJ),
            "-o", str(RUN / "sim_tb"),
        ]
        rc_build = run(build_cmd, log, timeout_s=180)
        if rc_build != 0:
            log.write(f"VERILATOR_BUILD_FAILED rc={rc_build}\n")
            log.write(f"exit:{rc_build}\n")
            return rc_build

        log.write("VERILATOR_BUILD_OK\n")

        # ---- Sim step ----
        # sim_tb writes coverage.dat in its CWD; run from RUN dir
        sim_cmd = [str(RUN / "sim_tb")]
        log.write(f"\n--- SIM CWD: {RUN} ---\n")
        log.flush()
        try:
            proc = subprocess.run(
                sim_cmd, cwd=str(RUN),
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=120, text=True,
            )
            rc_sim = proc.returncode
            log.write(proc.stdout or "")
        except subprocess.TimeoutExpired:
            rc_sim = 124
            log.write("TIMEOUT\n")
        except OSError as e:
            rc_sim = 127
            log.write(f"EXEC_ERROR: {e}\n")

        log.write(f"\nSIM rc={rc_sim}\n")
        log.write(f"exit:{rc_sim}\n")

        log.write(f"\nSIM rc={rc_sim}\n")
        log.write(f"exit:{rc_sim}\n")

    # ---- Coverage step ----
    cov_dat = RUN / "coverage.dat"
    if cov_dat.exists():
        with open(COV_SUMM, "w") as cs:
            try:
                cov_proc = subprocess.run(
                    [VER_COV, "--write-info", str(COV / "coverage.info"),
                     str(cov_dat)],
                    capture_output=True, text=True, timeout=60,
                    cwd=str(RUN),
                )
                cs.write(cov_proc.stdout or "")
                cs.write(cov_proc.stderr or "")
                # Also write a human-readable percent summary
                pct_proc = subprocess.run(
                    [VER_COV, str(cov_dat)],
                    capture_output=True, text=True, timeout=60,
                    cwd=str(RUN),
                )
                cs.write("\n--- verilator_coverage summary ---\n")
                cs.write(pct_proc.stdout or "")
                cs.write(pct_proc.stderr or "")
            except Exception as e:
                cs.write(f"COVERAGE_TOOL_ERROR: {e}\n")
    else:
        COV_SUMM.write_text("NO_COVERAGE_DAT\n")

    # ---- Parse results ----
    parse_cmd = [
        PY, str(PARSE_SCRIPT),
        "--summary", str(COV_SUMM),
        "--sim-log", str(SIM_LOG),
        "--out", str(DYN_EVID),
        "--sim-rc", str(rc_sim),
        "--cov-scope", "gpgpu_subsystem_wrapper",
    ]
    parse_proc = subprocess.run(parse_cmd, capture_output=True, text=True)
    if parse_proc.returncode != 0:
        print(f"WARNING: parse_verilator returned {parse_proc.returncode}")
        print(parse_proc.stdout)
        print(parse_proc.stderr)

    print(f"SIM log:    {SIM_LOG}")
    print(f"Dyn evid:   {DYN_EVID}")
    print(f"Build rc:   {rc_build}  Sim rc: {rc_sim}")
    return rc_sim


if __name__ == "__main__":
    sys.exit(main())
