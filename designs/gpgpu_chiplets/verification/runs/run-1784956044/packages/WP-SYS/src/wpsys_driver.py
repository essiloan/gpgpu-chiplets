#!/home/s8/Babel/.venv/bin/python
"""wpsys_driver.py -- FRESH dynamic + coverage rerun for WP-SYS on RTL-C-0031.

Binding (do NOT edit; authoritative):
  - RTL candidate: RTL-C-0031@d-463c2bdeef690e42ff2d7719
  - Run tag:       run-1784956044
  - Authority:     ARCH-R-0005  (TIER_P 90/80/70)
  - Backend:       Verilator 5.050 primary (+ verilator_coverage), gcc-toolset-13

Adjudication of prior-round 6 STUB_LIMITATION checks:
  All 6 are REPAIRED at the SV TB via C31 port-tie stimulus on the M08 wrapper
  (launch_gate=1 open, event_epoch_i=0, m08_first_fault_evt_ack_i=1) plus real
  BUSY/STATUS observation. None remain stub-limited; none are typed blockers.

Recipe (matches canonical run-1784950932 build_all_wps.py::build_wp_sys):
  Verilator --binary --timing -CFLAGS -fcoroutines --coverage-line
  --coverage-toggle + gcc-toolset-13 sourced in subprocess env.

Outputs:
  <pkg>/build/coverage.dat
  <pkg>/build/sim_stdout.log
  <pkg>/build/compile.log
  <pkg>/build/coverage_summary.txt
  <pkg>/build/driver_result.json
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
from typing import Optional

BABEL_ROOT = Path("/home/s8/Babel")
DESIGN = BABEL_ROOT / "designs/gpgpu_chiplets"
RUN = DESIGN / "verification/runs/run-1784956044"
PKG = RUN / "packages/WP-SYS"
BUILD = PKG / "build"

# Canonical RTL source roots (C31 working tree = candidate bytes)
RTL = DESIGN / "rtl"
RTL_CTRL = RTL / "ctrl"
RTL_DRAM = RTL / "dram"

# gpu_stub from WP-COMPUTE (byte-identical e4c87072... to canonical run)
GPU_STUB = RUN / "packages/WP-COMPUTE/src/gpu_stub.sv"

# Toolchain (s8 user-native binaries, license-free)
VER_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE = Path("/opt/rh/gcc-toolset-13/enable")

TOP = "tb_wp_sys_e2e_cov"
TB_SV = PKG / "src/tb_wp_sys_e2e_cov.sv"

# Common warning suppression (matches canonical SV TB build)
COMMON_WNO = [
    "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH", "-Wno-MULTIDRIVEN",
    "-Wno-TIMESCALEMOD", "-Wno-INITIALDLY", "-Wno-SYNCASYNCNET",
    "-Wno-CASEINCOMPLETE", "-Wno-ENUMVALUE",
]


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def sha256_file(p: Path) -> Optional[str]:
    if not p.is_file():
        return None
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def build_env_with_gcc13() -> dict:
    """Source gcc-toolset-13 in a subprocess and harvest its env deltas.
    Required for Verilator --timing (coroutines need GCC>=12 + -fcoroutines)."""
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
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH",
                         "INFOPATH", "PCP_DIR"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated (PATH CC={env.get('CC','?')})")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 missing at {GCC13_ENABLE}")
    return env


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 900, label: str = "") -> tuple[int, float, str]:
    print(f"[{stamp()}] {label}: starting {argv[0]} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    t0 = time.monotonic()
    captured = ""
    with open(log_path, "w") as flog:
        try:
            proc = subprocess.run(
                argv, env=env, cwd=cwd,
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=timeout_s, text=True,
            )
            captured = proc.stdout or ""
            flog.write(captured)
            sys.stdout.write(captured)
            rc = proc.returncode
        except subprocess.TimeoutExpired as e:
            captured = (e.stdout or "") if isinstance(e.stdout, str) else ""
            flog.write(f"\nTIMEOUT after {timeout_s}s\n")
            flog.write(captured)
            print(f"[{stamp()}] {label}: TIMEOUT")
            rc = 124
    dt = time.monotonic() - t0
    print(f"[{stamp()}] {label}: rc={rc} wall={dt:.3f}s")
    return rc, dt, captured


def parse_markers(stdout: str) -> dict:
    """Extract BB_TEST_BEGIN/CHECK/END counts and per-check verdicts."""
    begins = len(re.findall(r"^BB_TEST_BEGIN\b", stdout, re.MULTILINE))
    ends = len(re.findall(r"^BB_TEST_END\b", stdout, re.MULTILINE))
    checks = re.findall(
        r"^BB_CHECK\s+name=(\S+)\s+status=(\S+)", stdout, re.MULTILINE)
    chk_pass = sum(1 for _, s in checks if s.upper().startswith("PASS"))
    chk_fail = sum(1 for _, s in checks if s.upper().startswith("FAIL"))
    # Final verdict line
    verdict_m = re.search(
        r"^BB_TEST_END\s+verdict=(\S+)\s+errors=(\d+)\s+warnings=(\d+)",
        stdout, re.MULTILINE)
    verdict = verdict_m.group(1) if verdict_m else "unknown"
    errors = int(verdict_m.group(2)) if verdict_m else -1
    # exit:N token
    exit_m = re.search(r"^exit:(\d+)", stdout, re.MULTILINE)
    exit_tok = int(exit_m.group(1)) if exit_m else None
    return {
        "bb_test_begin_count": begins,
        "bb_test_end_count": ends,
        "bb_check_total": len(checks),
        "bb_check_pass_count": chk_pass,
        "bb_check_fail_count": chk_fail,
        "per_check": [{"name": n, "status": s} for n, s in checks],
        "final_verdict": verdict,
        "final_errors": errors,
        "exit_token": exit_tok,
        "marker_protocol_conformant": begins >= 1 and ends >= 1,
        "no_bare_display_verdict": verdict != "unknown",
    }


def parse_coverage_summary(cov_log: str) -> dict:
    """Parse coverage percentages from verilator_coverage stdout.

    Canonical format (Verilator 5.050):
        Coverage Summary:
          line      : 78.9% (  261/  331)
          toggle    : 33.3% ( 6873/20652)
          branch    : 68.0% (  329/  484)
          expr      : 71.2% (  445/  625)
    """
    def grab(label):
        m = re.search(
            rf"^\s*{label}\s*:\s*(\d+(?:\.\d+)?)\%\s*\(\s*(\d+)\s*/\s*(\d+)\)",
            cov_log, re.MULTILINE)
        if m:
            return {"pct": float(m.group(1)),
                    "hit": int(m.group(2)), "total": int(m.group(3))}
        return {"pct": 0.0, "hit": 0, "total": 0}
    return {
        "line": grab("line"),
        "branch": grab("branch"),
        "toggle": grab("toggle"),
        "expr": grab("expr"),
    }


def main() -> int:
    BUILD.mkdir(parents=True, exist_ok=True)
    env = build_env_with_gcc13()
    print(f"[{stamp()}] Verilator pin check: ", end="")
    try:
        v = subprocess.run([str(VER_BIN), "--version"],
                           capture_output=True, text=True, env=env, timeout=10)
        print(v.stdout.strip().split("\n")[0])
    except Exception as e:
        print(f"ERROR: {e}")
        return 2

    # Validate source files exist
    sv_files = [
        RTL_DRAM / "dram_stack_controller.sv",
        RTL_DRAM / "dram_stack_blackbox.sv",
        GPU_STUB,
        RTL_CTRL / "gpgpu_subsystem_wrapper.sv",
        TB_SV,
    ]
    missing = [str(p) for p in sv_files if not p.is_file()]
    if missing:
        print(f"[{stamp()}] FATAL: missing source files: {missing}")
        return 2
    for p in sv_files:
        print(f"  src: {p}  sha256={sha256_file(p)[:16]}")

    obj_dir = BUILD / "obj_dir"
    obj_dir.mkdir(parents=True, exist_ok=True)

    # =====================================================================
    # COMPILE
    # =====================================================================
    build_argv = [
        str(VER_BIN), "--binary", "--timing", "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--sv", *COMMON_WNO,
        "--Mdir", str(obj_dir), "--top-module", TOP, "--build-jobs", "8",
    ] + [str(p) for p in sv_files]
    compile_rc, compile_dt, _ = run_cmd(
        build_argv, env, str(BUILD),
        BUILD / "compile.log", 900, "WP-SYS_compile")

    result = {
        "package_id": "WP-SYS",
        "run_tag": "run-1784956044",
        "rtl_candidate_id": "RTL-C-0031",
        "candidate_digest": "d-463c2bdeef690e42ff2d7719",
        "profile": "system-gpgpu-no-uvm",
        "authority": "ARCH-R-0005",
        "backend": {
            "tool": "verilator",
            "resolved_path": str(VER_BIN),
            "coverage_tool": str(VER_COV),
            "gcc_toolchain": "gcc-toolset-13 (sourced in subprocess env)",
        },
        "sources": [{"path": str(p), "sha256": sha256_file(p)}
                    for p in sv_files],
        "phases": {
            "compile": {
                "rc": compile_rc,
                "walltime_s": round(compile_dt, 3),
                "timeout_s": 900,
                "log": "build/compile.log",
            },
        },
    }

    sim_rc = None
    sim_dt = 0.0
    markers = {}
    if compile_rc == 0:
        sim_bin = obj_dir / f"V{TOP}"
        # WP-SYS SV TB writes coverage.dat directly to its CWD via
        # +verilator+coverage+file (default logs/coverage.dat when not given,
        # so we pass it explicitly to land in build/coverage.dat).
        cov_dat = BUILD / "coverage.dat"
        sim_argv = [str(sim_bin),
                    f"+verilator+coverage+file+{cov_dat}"]
        sim_rc, sim_dt, sim_stdout = run_cmd(
            sim_argv, env, str(BUILD),
            BUILD / "sim_stdout.log", 600, "WP-SYS_simulate")
        # Append the exit token line the way the canonical recipe does
        with open(BUILD / "sim_stdout.log", "a") as f:
            f.write(f"\nexit:{sim_rc}\n")
        markers = parse_markers(sim_stdout)
        result["phases"]["simulate"] = {
            "rc": sim_rc,
            "walltime_s": round(sim_dt, 3),
            "timeout_s": 600,
            "terminating_signal": None,  # populated below if SIGSEGV/SIGABRT
            "stdout_log": "build/sim_stdout.log",
            "coverage_dat_path": "build/coverage.dat",
            "coverage_dat_in_build_dir": cov_dat.is_file(),
            **markers,
        }
        # Detect terminating signal (sim crash)
        if sim_rc not in (0, 1):
            result["phases"]["simulate"]["terminating_signal"] = (
                f"non_zero_rc={sim_rc}")
    else:
        result["phases"]["simulate"] = {"rc": None,
                                         "note": "compile failed; sim skipped"}

    # =====================================================================
    # COVERAGE
    # =====================================================================
    cov_rc = None
    cov_dt = 0.0
    cov_summary = {}
    cov_dat = BUILD / "coverage.dat"
    cov_sha = sha256_file(cov_dat)
    if cov_sha:
        cov_rc, cov_dt, cov_log = run_cmd(
            [str(VER_COV), str(cov_dat)], env, str(BUILD),
            BUILD / "coverage_summary.txt", 120, "WP-SYS_coverage")
        cov_summary = parse_coverage_summary(cov_log)
        result["phases"]["coverage"] = {
            "rc": cov_rc,
            "walltime_s": round(cov_dt, 3),
            "coverage_dat_path": "build/coverage.dat",
            "coverage_dat_size_bytes": cov_dat.stat().st_size,
            "coverage_dat_sha256": cov_sha,
            "coverage_summary_info": "build/coverage_summary.txt",
            "log": "build/coverage_summary.txt",
            "measured": cov_summary,
        }
    else:
        result["phases"]["coverage"] = {"rc": None,
                                         "note": "no coverage.dat produced"}

    # Overall status (honest, fail-closed)
    compile_ok = compile_rc == 0
    # Sim PASS = rc 0 AND final_verdict==pass AND no FAIL markers
    sim_pass = (sim_rc == 0 and markers.get("final_verdict") == "pass"
                and markers.get("bb_check_fail_count", 1) == 0)
    cov_ok = cov_rc == 0 and cov_sha is not None
    if compile_ok and sim_pass and cov_ok:
        overall = "pass"
    elif compile_ok and cov_ok and not sim_pass:
        # compile + coverage worked but a real check failed (RTL defect)
        overall = "sim_failed"
    elif not compile_ok:
        overall = "compile_failed"
    else:
        overall = "tool_error"
    result["overall_status"] = overall
    result["overall_status_rationale"] = (
        f"compile_ok={compile_ok} (rc={compile_rc}); "
        f"sim_pass={sim_pass} (rc={sim_rc}, verdict={markers.get('final_verdict')}, "
        f"checks pass={markers.get('bb_check_pass_count')}/"
        f"fail={markers.get('bb_check_fail_count')}); "
        f"coverage_ok={cov_ok} (rc={cov_rc}).")

    out_json = BUILD / "driver_result.json"
    with open(out_json, "w") as f:
        json.dump(result, f, indent=2)
    print(f"\n[{stamp()}] WROTE {out_json}")
    print(f"=== WP-SYS RESULT: {overall} ===")
    print(f"  compile_rc={compile_rc} sim_rc={sim_rc} cov_rc={cov_rc}")
    if markers:
        print(f"  markers: BEGIN={markers.get('bb_test_begin_count')} "
              f"END={markers.get('bb_test_end_count')} "
              f"verdict={markers.get('final_verdict')} "
              f"pass={markers.get('bb_check_pass_count')} "
              f"fail={markers.get('bb_check_fail_count')}")
    if cov_summary:
        print(f"  coverage: line={cov_summary['line']['pct']}% "
              f"branch={cov_summary['branch']['pct']}% "
              f"toggle={cov_summary['toggle']['pct']}%")
    return 0 if overall == "pass" else 1


if __name__ == "__main__":
    sys.exit(main())
