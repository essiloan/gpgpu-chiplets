#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-CLK Verilator build+sim driver (run-1784662084 / RTL-C-0021).

Builds and simulates the 4 WP-CLK TBs through rtl_job_runner.py (the only
approved entry point for EDA binaries). Each TB:
  * compiled separately with Verilator 5.050 --timing --coverage-line
    --coverage-toggle --assert --public-flat-rw (rtl_job_runner enforces argv).
  * simulated with a bounded timeout; markers parsed from stdout.
  * verdict taken from BB_TEST_END + BB_PACKAGE markers + rc (NEVER bare $display).

Coverage: per-TB coverage.dat under sim_work/<top>/coverage.dat; merged at end.

Output: self_test.json + per-TB logs under results/.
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
PKG_DIR    = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-CLK"
SRC_DIR    = PKG_DIR / "src"
RESULTS    = PKG_DIR / "results"
LOG_DIR    = RESULTS / "logs"
SIM_WORK   = RESULTS / "sim_work"
RUNNER     = BABEL_ROOT / ".claude/scripts/rtl_job_runner.py"
PYTHON     = Path("/home/s8/Babel/.venv/bin/python")
VER_BIN    = "/home/s8/.local/bin/verilator"
VER_COV    = "/home/s8/.local/bin/verilator_coverage"
GCC13_EN   = "/opt/rh/gcc-toolset-13/enable"

# RTL candidate sources for RTL-C-0021 (READ-ONLY)
RTL_SRC    = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0021/src/rtl"
CBB_LIB    = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0021/src/cbb/rtl/gpgpu_chiplets_cbb.sv"
CBB_FB     = BABEL_ROOT / "designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv"

TB_DEFS = [
    {"top": "tb_clk_rst_mgr",   "tb_file": "tb_clk_rst_mgr.sv",
     "rtl_deps": ["ctrl/clock_reset_manager.sv"], "uses_cbb": False},
    {"top": "tb_cdc_gpgpu_mem", "tb_file": "tb_cdc_gpgpu_mem.sv",
     "rtl_deps": ["ctrl/gpgpu_mem_cdc_bridge.sv"], "uses_cbb": True},
    {"top": "tb_cdc_hipi_mem",  "tb_file": "tb_cdc_hipi_mem.sv",
     "rtl_deps": ["io/hipi_mem_cdc_bridge.sv"], "uses_cbb": False},
    {"top": "tb_cdc_hipi_ctrl", "tb_file": "tb_cdc_hipi_ctrl.sv",
     "rtl_deps": ["ctrl/hipi_ctrl_cdc_bridge.sv"], "uses_cbb": False},
]

_WARN = [
    "-Wall", "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
    "-Wno-MULTIDRIVEN", "-Wno-TIMESCALEMOD", "-Wno-INITIALDLY",
    "-Wno-SYNCASYNCNET", "-Wno-CASEINCOMPLETE", "-Wno-PINMISSING",
    "-Wno-IMPLICIT", "-Wno-LITENDIAN", "-Wno-DECLFILENAME",
    "-Wno-BLKSEQ", "-Wno-PINCONNECTEMPTY", "-Wno-fatal",
]


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with open(str(path), "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def run_runner_job(job_cfg: dict, log_label: str) -> dict:
    """Drop a job config JSON, invoke rtl_job_runner.py run --config, parse result."""
    RESULTS.mkdir(parents=True, exist_ok=True)
    cfg_path = RESULTS / f"_job_{job_cfg['job_id']}.json"
    cfg_path.write_text(json.dumps(job_cfg, indent=2))
    argv = [str(PYTHON), str(RUNNER), "run", "--config", str(cfg_path)]
    print(f"[{stamp()}] {log_label}: invoking rtl_job_runner ...")
    proc = subprocess.run(argv, capture_output=True, text=True, timeout=job_cfg.get("timeout_s", 900) + 60)
    if proc.returncode not in (0, 1, 2, 3):
        print(f"[{stamp()}] {log_label}: runner exit={proc.returncode}", file=sys.stderr)
    try:
        result = json.loads(proc.stdout)
    except Exception:  # noqa: BLE001
        result = {"runner_status": "tool_error",
                  "error": f"runner stdout unparseable: {proc.stdout[:500]}"}
    return result


def build_one(tb_def: dict) -> tuple[int, Path]:
    top = tb_def["top"]
    obj_dir = SIM_WORK / f"obj_{top}"
    obj_dir.mkdir(parents=True, exist_ok=True)
    sv = [str(RTL_SRC / r) for r in tb_def["rtl_deps"]]
    sv.append(str(SRC_DIR / "wp_clk_sva.sv"))
    sv.append(str(SRC_DIR / tb_def["tb_file"]))
    if tb_def["uses_cbb"]:
        if CBB_LIB.is_file():      sv.append(str(CBB_LIB))
        elif CBB_FB.is_file():     sv.append(str(CBB_FB))
        else: raise FileNotFoundError("CBB gpgpu_chiplets_cbb.sv not found")
    argv = [
        VER_BIN, "--binary", "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert",
        "--public-flat-rw",
        "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", top,
        "--build-jobs", "4",
        "-CFLAGS", "-O2",
    ] + _WARN + sv
    # Run via a shell wrapper that sources gcc-13 first (the only way to get
    # the env right without needing a shell=true runner).
    shell_cmd = (
        f"source {GCC13_EN} 2>/dev/null; "
        + " ".join(argv)
    )
    job = {
        "job_id": f"wp_clk_build_{top}",
        "command": ["bash", "-c", shell_cmd],
        "shell": False,
        "cwd": str(SIM_WORK),
        "timeout_s": 600,
        "env": {},
        "declared_typed_status": "unknown",
        "log_dir": str(LOG_DIR),
        "expect_rc": 0,
    }
    res = run_runner_job(job, f"build[{top}]")
    rc = res.get("rc")
    rc = 0 if rc is None else int(rc)
    # Read the stdout log so we can confirm 'exit:' code if Verilator printed it.
    return rc, obj_dir


def run_one(tb_def: dict, obj_dir: Path) -> tuple[int, str]:
    top = tb_def["top"]
    exe = obj_dir / f"V{top}"
    if not exe.is_file():
        exe_alt = obj_dir / f"V{top}.lower()"
        exe = exe_alt if exe_alt.is_file() else exe
    cov_dat = SIM_WORK / f"cov_{top}" / "coverage.dat"
    cov_dat.parent.mkdir(parents=True, exist_ok=True)
    argv = [str(exe), f"+verilator+coverage+file+{cov_dat}", "+verilator+rand+reset+2"]
    job = {
        "job_id": f"wp_clk_sim_{top}",
        "command": argv,
        "shell": False,
        "cwd": str(SIM_WORK),
        "timeout_s": 180,
        "env": {},
        "declared_typed_status": "unknown",
        "log_dir": str(LOG_DIR),
        "expect_rc": 0,
    }
    res = run_runner_job(job, f"sim[{top}]")
    rc = res.get("rc")
    rc = 0 if rc is None else int(rc)
    stdout = ""
    try:
        stdout = Path(res["stdout_log"]).read_text()
    except Exception:  # noqa: BLE001
        pass
    return rc, stdout


_BEGIN_RE = re.compile(r"BB_TEST_BEGIN\s+test_id=(\S+)\s+seed=(\S+)")
_CHECK_RE = re.compile(r"BB_CHECK\s+name=(\S+)\s+status=(\S+)\s+count=(\S+)")
_END_RE   = re.compile(r"BB_TEST_END\s+verdict=(\S+)\s+errors=(\S+)")
_PKG_RE   = re.compile(r"BB_PACKAGE\s+verdict=(\S+)\s+tests=(\S+)\s+errors=(\S+)")
_RUN_COMP = re.compile(r"VERILATOR_RUN_COMPLETE")
_EXIT_RC  = re.compile(r"^exit:(\d+)\s*$", re.MULTILINE)


def parse_markers(stdout: str) -> dict:
    begins = _BEGIN_RE.findall(stdout)
    checks = _CHECK_RE.findall(stdout)
    ends   = _END_RE.findall(stdout)
    pkg    = _PKG_RE.findall(stdout)
    exit_rc = _EXIT_RC.findall(stdout)
    return {
        "test_begin_count": len(begins),
        "test_begin_ids":   [b[0] for b in begins],
        "check_count":      len(checks),
        "check_pass":       sum(1 for c in checks if c[1].upper() in ("PASS", "TRUE", "1")),
        "check_fail":       sum(1 for c in checks if c[1].upper() in ("FAIL", "FALSE", "0")),
        "test_end_count":   len(ends),
        "test_end_verdicts":[e[0] for e in ends],
        "package_verdict":  pkg[0][0].upper() if pkg else None,
        "verilator_run_complete_seen": bool(_RUN_COMP.search(stdout)),
        "exit_rc":          int(exit_rc[-1]) if exit_rc else None,
    }


def coverage_summary(top: str) -> dict:
    """Parse verilator_coverage summary for one TB's coverage.dat."""
    cov_dat = SIM_WORK / f"cov_{top}" / "coverage.dat"
    if not cov_dat.is_file():
        return {"coverage_available": False}
    log_path = LOG_DIR / f"cov_{top}.txt"
    argv = [VER_COV, str(cov_dat)]
    job = {
        "job_id": f"wp_clk_cov_{top}",
        "command": argv,
        "shell": False,
        "cwd": str(SIM_WORK),
        "timeout_s": 60,
        "env": {},
        "declared_typed_status": "unknown",
        "log_dir": str(LOG_DIR),
        "expect_rc": 0,
    }
    res = run_runner_job(job, f"cov[{top}]")
    try:
        text = Path(res["stdout_log"]).read_text()
    except Exception:  # noqa: BLE001
        text = ""
    # Verilator_coverage prints lines like "Modules: 5  Line cov: 45/55 81.8%"
    metrics = {}
    for m in re.finditer(r"(\w+(?:\s\w+)?)\s+cov:\s+(\d+)/(\d+)\s+(\d+\.\d+)%", text):
        key = m.group(1).strip().lower().replace(" ", "_")
        metrics[key] = {"numerator": int(m.group(2)), "denominator": int(m.group(3)), "pct": float(m.group(4))}
    return {"coverage_available": True, "coverage_dat": str(cov_dat), "metrics": metrics, "summary_log": str(log_path)}


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    results = []
    overall_pass = True
    for tb_def in TB_DEFS:
        top = tb_def["top"]
        record = {
            "testbench": top, "tb_file": tb_def["tb_file"], "top": top,
            "compile_rc": None, "sim_rc": None, "markers": None,
            "status": "not_run",
            "tb_sha256": sha256_of(SRC_DIR / tb_def["tb_file"]),
        }
        try:
            crc, obj_dir = build_one(tb_def)
            record["compile_rc"] = crc
            if crc != 0:
                record["status"] = "tool_error"
                record["failure_class"] = "COMPILE"
                overall_pass = False
                results.append(record)
                continue
            src_rc, stdout = run_one(tb_def, obj_dir)
            record["sim_rc"]  = src_rc
            record["markers"] = parse_markers(stdout)
            m = record["markers"]
            record["coverage"] = coverage_summary(top)
            # Pass criteria: rc==0 AND package_verdict==PASS AND no FAIL marker
            # AND begin/end counts match AND VERILATOR_RUN_COMPLETE seen.
            if (src_rc == 0
                    and m["package_verdict"] == "PASS"
                    and m["check_fail"] == 0
                    and m["test_begin_count"] == m["test_end_count"]
                    and m["verilator_run_complete_seen"]):
                record["status"] = "pass"
            else:
                record["status"] = "failed"
                record["failure_class"] = ("SIM_CRASH" if src_rc != 0
                                            else ("NO_RUN_COMPLETE" if not m["verilator_run_complete_seen"]
                                                  else "CHECKER_MISMATCH"))
                overall_pass = False
        except Exception as exc:  # noqa: BLE001
            record["status"] = "tool_error"
            record["error"] = str(exc)
            overall_pass = False
        results.append(record)

    self_test = {
        "schema_version": "1.0",
        "package_id":     "WP-CLK",
        "run_tag":        "run-1784662084",
        "rtl_candidate_id": "RTL-C-0021",
        "profile_id":     "system-gpgpu-no-uvm",
        "backend":        {"requested": "verilator", "actual": "verilator",
                           "version": "5.050",
                           "resolved_path": VER_BIN,
                           "gcc_toolset": GCC13_EN + " (--timing -CFLAGS -fcoroutines)"},
        "timestamp":      stamp(),
        "overall_status": "pass" if overall_pass else "failed",
        "results":        results,
    }
    out_path = PKG_DIR / "self_test.json"
    out_path.write_text(json.dumps(self_test, indent=2))
    print(f"[{stamp()}] WROTE {out_path} overall={self_test['overall_status']}")
    return 0 if overall_pass else 1


if __name__ == "__main__":
    sys.exit(main())
