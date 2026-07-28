#!/home/s8/Babel/.venv/bin/python
"""run_sim.py — WP-COMPUTE Verilator build+sim driver (run-1784211569).
Coverage: --coverage --coverage-line --coverage-toggle.
TB: tb_wp_compute_cov.sv (SV; Verilator handles coverage.dat write via
    VerilatedCov context finalization triggered by $finish).
"""
from __future__ import annotations
import hashlib, json, os, subprocess, sys, time
from pathlib import Path

WORK        = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-COMPUTE")
SRC         = WORK / "src"
RUN         = WORK / "run"
OBJ         = RUN / "obj_dir"
COV         = RUN / "cov_work"
SIM_LOG     = RUN / "sim.log"
COV_SUMM    = RUN / "coverage_summary.txt"
DYN_EVID    = RUN / "dynamic_evidence.json"

VERILATOR   = "/home/s8/.local/bin/verilator"
VER_COV     = "/home/s8/.local/bin/verilator_coverage"
PARSE_SCRIPT = Path("/home/s8/Babel/.claude/scripts/verification/parse_verilator.py")
PY          = "/home/s8/Babel/.venv/bin/python"
GCC13_ENABLE = Path("/opt/rh/gcc-toolset-13/enable")

FILE_LIST   = SRC / "file_list.f"


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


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


def run(cmd: list, log_fh, timeout_s: int = 400, env: dict = None) -> int:
    log_fh.write(f"\n--- CMD: {' '.join(cmd[:4])} ---\n")
    log_fh.flush()
    try:
        proc = subprocess.run(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=timeout_s, text=True, env=env,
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

    env = build_env_with_gcc13()

    with open(SIM_LOG, "w") as log:
        log.write(f"WP-COMPUTE cov sim started at {time.strftime('%Y-%m-%dT%H:%M:%SZ')}\n")

        build_cmd = [
            VERILATOR, "--cc", "--exe", "--binary", "--timing",
            "-CFLAGS", "-fcoroutines",
            "--coverage", "--coverage-line", "--coverage-toggle",
            "--top-module", "tb_wp_compute_cov",
            "-sv",
            "-Wno-WIDTHTRUNC", "-Wno-WIDTHEXPAND",
            "-Wno-UNUSED",
            "-f", str(FILE_LIST),
            "--Mdir", str(OBJ),
            "--build-jobs", "8",
            "-o", str(RUN / "sim_tb"),
        ]
        rc_build = run(build_cmd, log, timeout_s=300, env=env)
        if rc_build != 0:
            log.write(f"VERILATOR_BUILD_FAILED rc={rc_build}\nexit:{rc_build}\n")
            return rc_build
        log.write("VERILATOR_BUILD_OK\n")

        sim_cmd = [str(RUN / "sim_tb")]
        log.write(f"\n--- SIM CWD: {RUN} ---\n")
        log.flush()
        try:
            proc = subprocess.run(
                sim_cmd, cwd=str(RUN),
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=300, text=True, env=env,
            )
            rc_sim = proc.returncode
            log.write(proc.stdout or "")
        except subprocess.TimeoutExpired:
            rc_sim = 124; log.write("TIMEOUT\n")
        except OSError as e:
            rc_sim = 127; log.write(f"EXEC_ERROR: {e}\n")

        log.write(f"\nSIM rc={rc_sim}\nexit:{rc_sim}\n")

    # Coverage report
    cov_dat = RUN / "coverage.dat"
    if cov_dat.exists() and cov_dat.stat().st_size > 0:
        with open(COV_SUMM, "w") as cs:
            try:
                pct = subprocess.run(
                    [VER_COV, str(cov_dat)], capture_output=True, text=True,
                    timeout=60, cwd=str(RUN), env=env,
                )
                cs.write(pct.stdout or "")
                cs.write(pct.stderr or "")
            except Exception as e:
                cs.write(f"COVERAGE_TOOL_ERROR: {e}\n")
    else:
        COV_SUMM.write_text("NO_COVERAGE_DAT\n")

    # Parse results
    parse_cmd = [
        PY, str(PARSE_SCRIPT),
        "--summary", str(COV_SUMM),
        "--sim-log", str(SIM_LOG),
        "--out", str(DYN_EVID),
        "--sim-rc", str(rc_sim),
        "--cov-scope", "gpgpu_subsystem_wrapper",
    ]
    subprocess.run(parse_cmd, capture_output=True, text=True)

    print(f"SIM log:  {SIM_LOG}   rc={rc_sim}")
    return rc_sim


if __name__ == "__main__":
    sys.exit(main())
