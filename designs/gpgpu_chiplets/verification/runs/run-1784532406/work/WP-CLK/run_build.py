#!/home/s8/Babel/.venv/bin/python
"""run_build.py -- WP-CLK Verilator build+sim driver (run-1784532406, RTL-C-0017).

Builds and runs the WP-CLK testbench set against clock_reset_manager (M02):
  - tb_wp_clk_main.sv   (20 directed tests + RTL-C-0017 reset-clear witness)
  - tb_wp_clk_random.sv (1 random test, default seed 0xC0FFEE11, overridable)
  - tb_wp_clk_sva.sv    (bind-module SVA properties, --assert)
  - tb_wp_clk_cov.sv    (bind-module SystemVerilog covergroups)

Each TB emits BB_TEST_BEGIN/CHECK/END markers and a finite watchdog. Coverage
is captured via --coverage-line/toggle/user (SystemVerilog covergroups feed
user coverage) into coverage.dat and summarized by verilator_coverage.

Output files (under work/WP-CLK/run/):
  logs/verilator_build_main.log
  logs/sim_main.log
  logs/verilator_build_random.log
  logs/sim_random.log
  sim_work/coverage_main.dat
  sim_work/coverage_random.dat
  logs/coverage_summary.txt
  self_test.json (machine-readable)
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT = Path("/home/s8/Babel")
WORK_DIR   = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-CLK"
SRC_DIR    = WORK_DIR / "src"
RUN_DIR    = WORK_DIR / "run"
LOG_DIR    = RUN_DIR / "logs"
SIM_WORK   = RUN_DIR / "sim_work"

RTL_CTRL = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/ctrl"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 900, label: str = "") -> tuple[int, str]:
    print(f"[{stamp()}] {label}: {argv[0]} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    stdout_text = ""
    with open(str(log_path), "w") as flog:
        try:
            proc = subprocess.run(
                argv, env=env, cwd=cwd,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=timeout_s, text=True,
            )
            stdout_text = proc.stdout or ""
            flog.write(stdout_text)
            sys.stdout.write(stdout_text)
            rc = proc.returncode
        except subprocess.TimeoutExpired:
            msg = f"\nTIMEOUT after {timeout_s}s\n"
            flog.write(msg)
            print(f"[{stamp()}] TIMEOUT")
            stdout_text = msg
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc, stdout_text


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
    return env


def parse_markers(stdout: str) -> dict:
    """Parse BB_TEST_BEGIN/CHECK/END markers from stdout."""
    tests = []
    cur = None
    cur_checks = []
    for line in stdout.splitlines():
        m = re.match(r"BB_TEST_BEGIN\s+test_id=(\S+)\s+seed=(\S+)\s+candidate=(\S+)\s+run_tag=(\S+)\s+package_id=(\S+)", line)
        if m:
            cur = {
                "test_id": m.group(1),
                "seed":    m.group(2),
                "verif_candidate_id": m.group(3),
                "run_tag":  m.group(4),
                "package_id": m.group(5),
            }
            cur_checks = []
            continue
        m = re.match(r"BB_CHECK\s+name=(\S+)\s+status=(\S+)(?:\s+count=(\d+))?", line)
        if m:
            cur_checks.append({
                "name":   m.group(1),
                "status": m.group(2),
                "count":  int(m.group(3)) if m.group(3) else None,
            })
            continue
        m = re.match(r"BB_TEST_END\s+verdict=(\S+)\s+errors=(\d+)\s+warnings=(\d+)(?:\s+sim_time_fs=(\d+))?", line)
        if m and cur is not None:
            cur["checks"] = cur_checks
            cur["verdict"]  = m.group(1)
            cur["errors"]   = int(m.group(2))
            cur["warnings"] = int(m.group(3))
            cur["sim_time_fs"] = int(m.group(4)) if m.group(4) else None
            tests.append(cur)
            cur = None
            cur_checks = []
    return {"tests": tests}


def build_one(env: dict, top_module: str, sv_sources: list[str],
              log_name: str) -> int:
    obj_dir = SIM_WORK / f"obj_{top_module}"
    obj_dir.mkdir(parents=True, exist_ok=True)
    build_argv = [
        str(VERILATOR_BIN),
        "--binary",
        "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage",
        "--coverage-line",
        "--coverage-toggle",
        "--coverage-user",
        "--assert",
        "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", top_module,
        "--build-jobs", "4",
        "-Wall",
        "-Wno-UNUSED",
        "-Wno-UNDRIVEN",
        "-Wno-WIDTH",
        "-Wno-MULTIDRIVEN",
        "-Wno-TIMESCALEMOD",
        "-Wno-INITIALDLY",
        "-Wno-SYNCASYNCNET",
        "-Wno-CASEINCOMPLETE",
        "-Wno-PINMISSING",
        "-Wno-DECLFILENAME",
    ] + sv_sources
    rc, _ = run_cmd(build_argv, env=env, cwd=str(SIM_WORK),
                    log_path=LOG_DIR / log_name,
                    timeout_s=900, label=f"build/{top_module}")
    return rc


def sim_one(env: dict, top_module: str, cov_dat: Path, log_name: str,
            extra_plusargs: list[str] | None = None) -> tuple[int, str]:
    obj_dir = SIM_WORK / f"obj_{top_module}"
    sim_bin = obj_dir / f"V{top_module}"
    sim_argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
    if extra_plusargs:
        sim_argv += extra_plusargs
    rc, stdout = run_cmd(sim_argv, env=env, cwd=str(SIM_WORK),
                         log_path=LOG_DIR / log_name,
                         timeout_s=600, label=f"sim/{top_module}")
    return rc, stdout


def main() -> int:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()

    rtl_dut = str(RTL_CTRL / "clock_reset_manager.sv")
    self_test = {
        "package_id": "WP-CLK",
        "run_tag": "run-1784532406",
        "verif_candidate_id": "RTL-C-0017",
        "started_at": stamp(),
        "builds": [],
        "sims": [],
        "markers": {},
        "overall_rc": None,
    }

    # ---- Main TB build + sim ----
    rc_b = build_one(env, "tb_wp_clk_main",
                     [rtl_dut,
                      str(SRC_DIR / "tb_wp_clk_sva.sv"),
                      str(SRC_DIR / "tb_wp_clk_cov.sv"),
                      str(SRC_DIR / "tb_wp_clk_main.sv")],
                     "verilator_build_main.log")
    self_test["builds"].append({"top": "tb_wp_clk_main", "rc": rc_b})
    if rc_b != 0:
        self_test["overall_rc"] = rc_b
        _write_self_test(self_test)
        return rc_b

    cov_main = SIM_WORK / "coverage_main.dat"
    rc_s, stdout_main = sim_one(env, "tb_wp_clk_main", cov_main, "sim_main.log")
    self_test["sims"].append({"top": "tb_wp_clk_main", "rc": rc_s,
                              "coverage_dat": str(cov_main)})
    self_test["markers"]["tb_wp_clk_main"] = parse_markers(stdout_main)

    # ---- Random TB build + sim ----
    rc_b2 = build_one(env, "tb_wp_clk_random",
                      [rtl_dut,
                       str(SRC_DIR / "tb_wp_clk_sva.sv"),
                       str(SRC_DIR / "tb_wp_clk_cov.sv"),
                       str(SRC_DIR / "tb_wp_clk_random.sv")],
                      "verilator_build_random.log")
    self_test["builds"].append({"top": "tb_wp_clk_random", "rc": rc_b2})
    if rc_b2 != 0:
        self_test["overall_rc"] = rc_b2
        _write_self_test(self_test)
        return rc_b2

    cov_rand = SIM_WORK / "coverage_random.dat"
    rc_s2, stdout_rand = sim_one(env, "tb_wp_clk_random", cov_rand, "sim_random.log",
                                 extra_plusargs=["seed=C0FFEE11"])
    self_test["sims"].append({"top": "tb_wp_clk_random", "rc": rc_s2,
                              "coverage_dat": str(cov_rand)})
    self_test["markers"]["tb_wp_clk_random"] = parse_markers(stdout_rand)

    # ---- Coverage summary ----
    summary_path = LOG_DIR / "coverage_summary.txt"
    parts = []
    for cov in [cov_main, cov_rand]:
        if cov.is_file() and cov.stat().st_size > 0:
            rc_c, out_c = run_cmd([str(VER_COV_BIN), str(cov)], env=env,
                                  cwd=str(SIM_WORK),
                                  log_path=summary_path.with_name(
                                      cov.name + ".summary.txt"),
                                  timeout_s=60, label=f"cov/{cov.name}")
            parts.append(f"=== {cov.name} (rc={rc_c}) ===\n{out_c}\n")
        else:
            parts.append(f"=== {cov.name} ===\nNO_COVERAGE_DAT\n")
    summary_path.write_text("".join(parts))

    overall = 0 if (rc_s == 0 and rc_s2 == 0) else max(rc_s, rc_s2)
    self_test["overall_rc"] = overall
    self_test["finished_at"] = stamp()
    _write_self_test(self_test)

    print(f"[{stamp()}] overall_rc={overall}")
    return overall


def _write_self_test(data: dict) -> None:
    out = RUN_DIR / "self_test.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, indent=2))


if __name__ == "__main__":
    sys.exit(main())
