#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-CLK Verilator build+sim driver (run-1784602218 / RTL-C-0018).

Drives the package-level self-test: compile each TB separately, run it,
parse BB_TEST_BEGIN/BB_CHECK/BB_TEST_END markers, and emit per-TB self_test.json.

Tests:
  TB #1 tb_clk_rst_mgr     -- M02 clock_reset_manager (6 directed/random tests)
  TB #2 tb_cdc_gpgpu_mem   -- M09 gpgpu_mem_cdc_bridge (5 directed/random tests)
  TB #3 tb_cdc_hipi_mem    -- M12 hipi_mem_cdc_bridge (4 directed tests)
  TB #4 tb_cdc_hipi_ctrl   -- M13 hipi_ctrl_cdc_bridge (4 directed tests)

Each TB carries a finite watchdog; each checker emits BB_CHECK markers; verdict
is taken from BB_TEST_END (NEVER from a bare $display line).

Self-test result JSON (self_test.json) shape per TB:
  {"testbench": "...", "compile_rc": 0, "sim_rc": 0, "markers": {...}, "status": "pass"}
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784602218/work/WP-CLK"
SRC_DIR    = WORK_DIR / "src"
LOG_DIR    = WORK_DIR / "logs"
SIM_WORK   = WORK_DIR / "sim_work"

# RTL candidate sources (READ-ONLY; never written)
RTL_SRC = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0018/src/rtl"
CBB_LIB = RTL_SRC.parent / "cbb/rtl/gpgpu_chiplets_cbb.sv"  # src/cbb/rtl
# Fallback to project canonical CBB if the candidate has no inline cbb/rtl
CBB_FALLBACK = BABEL_ROOT / "designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with open(str(path), "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 600, label: str = "") -> tuple[int, str]:
    print(f"[{stamp()}] {label}: argv[0]={argv[0]} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    stdout_text = ""
    with open(str(log_path), "w") as flog:
        try:
            proc = subprocess.run(
                argv, env=env, cwd=cwd,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=timeout_s, text=True,
            )
            flog.write(proc.stdout or "")
            sys.stdout.write((proc.stdout or "")[-2000:])
            rc = proc.returncode
            stdout_text = proc.stdout or ""
        except subprocess.TimeoutExpired as exc:
            msg = f"\nTIMEOUT after {timeout_s}s\n"
            flog.write(msg)
            stdout_text = exc.stdout or ""
            if isinstance(stdout_text, bytes):
                stdout_text = stdout_text.decode("utf-8", errors="replace")
            flog.write(stdout_text)
            print(f"[{stamp()}] {label}: TIMEOUT rc=124")
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc, stdout_text


def gcc13_env() -> dict:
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
    return env


# Each TB needs: top module, list of RTL deps + the TB + the SVA file
TB_DEFS = [
    {
        "top":      "tb_clk_rst_mgr",
        "tb_file":  "tb_clk_rst_mgr.sv",
        "rtl_deps": ["ctrl/clock_reset_manager.sv"],
        "uses_cbb": False,
    },
    {
        "top":      "tb_cdc_gpgpu_mem",
        "tb_file":  "tb_cdc_gpgpu_mem.sv",
        "rtl_deps": ["ctrl/gpgpu_mem_cdc_bridge.sv"],
        "uses_cbb": True,   # gpgpu_mem_cdc_bridge instantiates cbb_async_fifo_gray
    },
    {
        "top":      "tb_cdc_hipi_mem",
        "tb_file":  "tb_cdc_hipi_mem.sv",
        "rtl_deps": ["io/hipi_mem_cdc_bridge.sv"],
        "uses_cbb": False,  # bundled async_gray_fifo inside the file
    },
    {
        "top":      "tb_cdc_hipi_ctrl",
        "tb_file":  "tb_cdc_hipi_ctrl.sv",
        "rtl_deps": ["ctrl/hipi_ctrl_cdc_bridge.sv"],
        "uses_cbb": False,  # bundled cbb_req_ack_sync inside the file
    },
]


_BUILD_WARNINGS = [
    "-Wall",
    "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
    "-Wno-MULTIDRIVEN", "-Wno-TIMESCALEMOD",
    "-Wno-INITIALDLY", "-Wno-SYNCASYNCNET",
    "-Wno-CASEINCOMPLETE", "-Wno-PINMISSING",
    "-Wno-IMPLICIT", "-Wno-LITENDIAN",
    "-Wno-DECLFILENAME",   # one file holds several SVA modules
    "-Wno-BLKSEQ",         # TB sampling uses blocking for index arithmetic
    "-Wno-PINCONNECTEMPTY",
    "-Wno-fatal",
]


def build_one(tb_def: dict, env: dict) -> tuple[int, str]:
    obj_dir = SIM_WORK / f"obj_{tb_def['top']}"
    obj_dir.mkdir(parents=True, exist_ok=True)
    sv_sources = [str(RTL_SRC / r) for r in tb_def["rtl_deps"]]
    sv_sources.append(str(SRC_DIR / "wp_clk_sva.sv"))
    sv_sources.append(str(SRC_DIR / tb_def["tb_file"]))
    if tb_def["uses_cbb"]:
        if CBB_LIB.is_file():
            sv_sources.append(str(CBB_LIB))
        elif CBB_FALLBACK.is_file():
            sv_sources.append(str(CBB_FALLBACK))
        else:
            raise FileNotFoundError("CBB library not found")
    argv = [
        str(VERILATOR_BIN),
        "--binary", "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage",
        "--coverage-line", "--coverage-toggle",
        "--assert",
        "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", tb_def["top"],
        "--build-jobs", "4",
        "-CFLAGS", "-O2",
    ] + _BUILD_WARNINGS + sv_sources
    rc, _ = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                    log_path=LOG_DIR / f"{tb_def['top']}_build.log",
                    timeout_s=600, label=f"build[{tb_def['top']}]")
    return rc, str(obj_dir)


def run_one(tb_def: dict, env: dict, obj_dir: str) -> tuple[int, str]:
    exe = Path(obj_dir) / f"V{tb_def['top']}"
    if not exe.is_file():
        # Verilator older builds use lowercase V<top>
        exe_alt = Path(obj_dir) / f"V{tb_def['top'].lower()}"
        if exe_alt.is_file():
            exe = exe_alt
    argv = [str(exe), "+verilator+rand+reset+2"]
    rc, stdout = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                         log_path=LOG_DIR / f"{tb_def['top']}_sim.log",
                         timeout_s=120, label=f"sim[{tb_def['top']}]")
    return rc, stdout


# Marker parsing
_BEGIN_RE = re.compile(r"BB_TEST_BEGIN\s+test_id=(\S+)\s+seed=(\S+)")
_CHECK_RE = re.compile(r"BB_CHECK\s+name=(\S+)\s+status=(\S+)\s+count=(\S+)")
_END_RE = re.compile(
    r"BB_TEST_END\s+verdict=(\S+)\s+errors=(\S+)\s+warnings=(\S+)\s+sim_time_fs=(\S+)"
)
_PKG_RE = re.compile(r"BB_PACKAGE\s+verdict=(\S+)\s+tests=(\S+)\s+errors=(\S+)")


def parse_markers(stdout: str) -> dict:
    begins = _BEGIN_RE.findall(stdout)
    checks = _CHECK_RE.findall(stdout)
    ends   = _END_RE.findall(stdout)
    pkg    = _PKG_RE.findall(stdout)
    return {
        "test_begin_count": len(begins),
        "test_begin_ids":   [b[0] for b in begins],
        "check_count":      len(checks),
        "check_pass":       sum(1 for c in checks if c[1] == "PASS"),
        "check_fail":       sum(1 for c in checks if c[1] == "FAIL"),
        "test_end_count":   len(ends),
        "test_end_verdicts":[e[0] for e in ends],
        "package_verdict":  pkg[0][0] if pkg else None,
    }


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)
    env = gcc13_env()

    results = []
    overall_pass = True
    for tb_def in TB_DEFS:
        top = tb_def["top"]
        record = {
            "testbench": top,
            "tb_file":   tb_def["tb_file"],
            "top":       top,
            "compile_rc": None,
            "sim_rc":     None,
            "markers":    None,
            "status":     "not_run",
        }
        try:
            crc, obj_dir = build_one(tb_def, env)
            record["compile_rc"] = crc
            if crc != 0:
                record["status"] = "tool_error"
                record["failure_class"] = "COMPILE"
                overall_pass = False
                results.append(record)
                continue
            src_rc, stdout = run_one(tb_def, env, obj_dir)
            record["sim_rc"]  = src_rc
            record["markers"] = parse_markers(stdout)
            m = record["markers"]
            # Status policy: pass only when sim_rc=0 AND package_verdict=PASS AND
            # no FAIL marker AND begin/end counts match.
            if (src_rc == 0
                    and m["package_verdict"] == "PASS"
                    and m["check_fail"] == 0
                    and m["test_begin_count"] == m["test_end_count"]):
                record["status"] = "pass"
            else:
                record["status"] = "failed"
                record["failure_class"] = "SIM_CRASH" if src_rc != 0 else "CHECKER_MISMATCH"
                overall_pass = False
        except Exception as exc:  # noqa: BLE001
            record["status"] = "tool_error"
            record["error"] = str(exc)
            overall_pass = False
        results.append(record)

    self_test = {
        "schema_version": "1.0",
        "package_id":     "WP-CLK",
        "run_tag":        "run-1784602218",
        "rtl_candidate_id": "RTL-C-0018",
        "profile_id":     "system-gpgpu-no-uvm",
        "backend":        {"requested": "verilator", "actual": "verilator",
                           "version": "5.050",
                           "resolved_path": str(VERILATOR_BIN)},
        "timestamp":      stamp(),
        "overall_status": "pass" if overall_pass else "failed",
        "results":        results,
    }
    out_path = WORK_DIR / "self_test.json"
    out_path.write_text(json.dumps(self_test, indent=2))
    print(f"[{stamp()}] WROTE {out_path} overall={self_test['overall_status']}")
    return 0 if overall_pass else 1


if __name__ == "__main__":
    sys.exit(main())
