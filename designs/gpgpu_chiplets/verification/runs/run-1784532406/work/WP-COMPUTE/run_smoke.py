#!/home/s8/Babel/.venv/bin/python
"""run_smoke.py — bounded WP-COMPUTE local self-test driver.

Builds and runs the smoke TB via Verilator --timing + gcc-toolset-13, captures
real process rc + stdout, writes self_test.json. This is a package build proof,
NOT the regression. Drives Verilator directly (the job_runner integration is
left to the coordinator's dynamic stage — here we only prove the package
builds and markers fire).
"""
from __future__ import annotations
import hashlib, json, os, subprocess, sys, time
from pathlib import Path

WORK        = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-COMPUTE")
SRC         = WORK / "src"
RUN         = WORK / "run"
OBJ         = RUN / "obj_dir_smoke"
SIM_LOG     = RUN / "smoke.log"
SELF_TEST   = WORK / "self_test.json"

VERILATOR   = "/home/s8/.local/bin/verilator"
GCC13_ENABLE = Path("/opt/rh/gcc-toolset-13/enable")

FILE_LIST   = SRC / "file_list_smoke.f"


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


def run(cmd: list, log_fh, timeout_s: int = 400, env: dict | None = None) -> int:
    log_fh.write(f"\n--- CMD: {' '.join(cmd[:6])} ---\n")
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
    env = build_env_with_gcc13()

    build_cmd = [
        VERILATOR, "--cc", "--exe", "--binary", "--timing",
        "-CFLAGS", "-fcoroutines",
        "--top-module", "tb_smoke",
        "-sv",
        "-Wno-WIDTHTRUNC", "-Wno-WIDTHEXPAND", "-Wno-UNUSED",
        "-f", str(FILE_LIST),
        "--Mdir", str(OBJ),
        "--build-jobs", "8",
        "-o", str(RUN / "smoke_tb"),
    ]

    with open(SIM_LOG, "w") as log:
        log.write(f"WP-COMPUTE smoke started at {time.strftime('%Y-%m-%dT%H:%M:%SZ')}\n")
        rc_build = run(build_cmd, log, timeout_s=300, env=env)
        if rc_build != 0:
            log.write(f"VERILATOR_BUILD_FAILED rc={rc_build}\n")
            _emit_self_test(build_rc=rc_build, sim_rc=None, stdout="")
            return rc_build
        log.write("VERILATOR_BUILD_OK\n")

        sim_cmd = [str(RUN / "smoke_tb")]
        try:
            proc = subprocess.run(
                sim_cmd, cwd=str(RUN),
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=120, text=True, env=env,
            )
            rc_sim = proc.returncode
            stdout_txt = proc.stdout or ""
            log.write(stdout_txt)
        except subprocess.TimeoutExpired:
            rc_sim = 124; stdout_txt = ""; log.write("SIM_TIMEOUT\n")
        except OSError as e:
            rc_sim = 127; stdout_txt = ""; log.write(f"SIM_EXEC_ERROR: {e}\n")

        log.write(f"\nSIM rc={rc_sim}\n")

    _emit_self_test(build_rc=0, sim_rc=rc_sim, stdout=stdout_txt)
    return rc_sim


def _emit_self_test(build_rc: int, sim_rc: int | None, stdout: str) -> None:
    begin = "BB_TEST_BEGIN" in stdout
    end = "BB_TEST_END" in stdout
    verdict = None
    for ln in stdout.splitlines():
        if "BB_TEST_END" in ln and "verdict=" in ln:
            v = ln.split("verdict=")[1].split()[0]
            verdict = v.rstrip(",")
            break
    n_pass = sum(1 for ln in stdout.splitlines() if "BB_CHECK" in ln and "status=PASS" in ln)
    n_fail = sum(1 for ln in stdout.splitlines() if "BB_CHECK" in ln and "status=FAIL" in ln)
    result = {
        "schema_version": "1.0",
        "package_id": "WP-COMPUTE",
        "run_tag": "run-1784532406",
        "backend": "verilator",
        "build_rc": build_rc,
        "sim_rc": sim_rc,
        "begin_marker_seen": begin,
        "end_marker_seen": end,
        "verdict": verdict,
        "n_pass": n_pass,
        "n_fail": n_fail,
        "markers_protocol_ok": begin and end and verdict is not None,
        "sim_log": str(SIM_LOG),
        "sim_log_sha256": sha256_file(SIM_LOG) if SIM_LOG.exists() else None,
        "emitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    SELF_TEST.write_text(json.dumps(result, indent=2))


if __name__ == "__main__":
    sys.exit(main())
