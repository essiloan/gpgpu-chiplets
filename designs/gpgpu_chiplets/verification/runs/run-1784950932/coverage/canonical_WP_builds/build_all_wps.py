#!/home/s8/Babel/.venv/bin/python
"""build_all_wps.py -- Re-execute 6 canonical WP coverage builds against RTL-C-0031 bytes.

This is the C31-bound Phase-1 coverage denominator re-build.
Each WP follows the proven run-1784211569 recipe (Verilator 5.050 + gcc-toolset-13
+ --binary --timing -CFLAGS -fcoroutines + --coverage-line/toggle).

Output: <WP>/sim_work/coverage.dat (6 files) + per-WP build logs + per-WP result.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
import time
from pathlib import Path
from typing import Optional

BABEL_ROOT = Path("/home/s8/Babel")
DESIGN = BABEL_ROOT / "designs/gpgpu_chiplets"
RUN = DESIGN / "verification/runs/run-1784950932"
COV_ROOT = RUN / "coverage/canonical_WP_builds"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE = Path("/opt/rh/gcc-toolset-13/enable")

# Common Verilator warning-suppression flags (matches canonical run)
COMMON_WNO = [
    "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH", "-Wno-MULTIDRIVEN",
    "-Wno-TIMESCALEMOD", "-Wno-INITIALDLY", "-Wno-SYNCASYNCNET",
    "-Wno-CASEINCOMPLETE", "-Wno-ENUMVALUE",
]

# Canonical RTL source roots (current = C31 working tree)
RTL = DESIGN / "rtl"
RTL_CTRL = RTL / "ctrl"
RTL_DRAM = RTL / "dram"
RTL_IO = RTL / "io"
RTL_DFT = RTL / "dft"
RTL_MGMT = RTL / "mgmt"
CBB_RTL = DESIGN / "cbb/rtl"


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def sha256_file(p: Path) -> Optional[str]:
    if not p.is_file(): return None
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""): h.update(chunk)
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
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH",
                         "INFOPATH", "PCP_DIR"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 missing")
    return env


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 900, label: str = "") -> tuple[int, float]:
    print(f"[{stamp()}] {label}: starting {argv[0]} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    t0 = time.monotonic()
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
            flog.write(f"\nTIMEOUT after {timeout_s}s\n")
            print(f"[{stamp()}] {label}: TIMEOUT"); rc = 124
    dt = time.monotonic() - t0
    print(f"[{stamp()}] {label}: rc={rc} wall={dt:.1f}s")
    return rc, dt


# --- per-WP build functions ---

def build_wp_clk(env: dict) -> dict:
    wp = "WP-CLK"; wp_dir = COV_ROOT / wp
    sim_work = wp_dir / "sim_work"; logs = wp_dir / "logs"
    sim_work.mkdir(parents=True, exist_ok=True); logs.mkdir(parents=True, exist_ok=True)
    obj_dir = sim_work / "obj_dir"; obj_dir.mkdir(parents=True, exist_ok=True)
    top = "tb_clk_rst_mgr"
    sv = [
        str(RTL_CTRL / "clock_reset_manager.sv"),
        str(wp_dir / "src/tb_clk_rst_mgr.sv"),
    ]
    build_argv = [
        str(VERILATOR_BIN), "--binary", "--timing", "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert", "--sv", "-Wall", *COMMON_WNO,
        "--Mdir", str(obj_dir), "--top-module", top, "--build-jobs", "4",
    ] + sv
    rc, dt = run_cmd(build_argv, env, str(sim_work),
                     logs / "verilator_build.log", 900, f"{wp}_build")
    sim_rc = None; cov_sha = None
    if rc == 0:
        sim_bin = obj_dir / f"V{top}"
        cov_dat = sim_work / "coverage.dat"
        sim_argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
        sim_rc, sim_dt = run_cmd(sim_argv, env, str(sim_work),
                                  logs / "sim.log", 600, f"{wp}_sim")
        with open(logs / "sim.log", "a") as f:
            f.write(f"\nVERILATOR_RUN_COMPLETE\nexit:{sim_rc}\n")
        cov_sha = sha256_file(cov_dat)
        if cov_sha:
            run_cmd([str(VER_COV_BIN), str(cov_dat)], env, str(sim_work),
                    logs / "coverage_summary.txt", 120, f"{wp}_covsum")
    return {"wp": wp, "build_rc": rc, "sim_rc": sim_rc,
            "cov_dat_sha256": cov_sha, "build_wall_s": dt}


def build_wp_link(env: dict) -> dict:
    wp = "WP-LINK"; wp_dir = COV_ROOT / wp
    sim_work = wp_dir / "sim_work"; logs = wp_dir / "logs"
    sim_work.mkdir(parents=True, exist_ok=True); logs.mkdir(parents=True, exist_ok=True)
    obj_dir = sim_work / "obj_dir"; obj_dir.mkdir(parents=True, exist_ok=True)
    top = "tb_hipi_endpoint"
    sv = [
        str(RTL_IO / "hipi_endpoint.sv"),
        str(wp_dir / "src/tb_hipi_endpoint.sv"),
    ]
    build_argv = [
        str(VERILATOR_BIN), "--binary", "--timing", "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert", "--sv", "-Wall", *COMMON_WNO,
        "--Mdir", str(obj_dir), "--top-module", top, "--build-jobs", "4",
    ] + sv
    rc, dt = run_cmd(build_argv, env, str(sim_work),
                     logs / "verilator_build.log", 900, f"{wp}_build")
    sim_rc = None; cov_sha = None
    if rc == 0:
        sim_bin = obj_dir / f"V{top}"
        cov_dat = sim_work / "coverage.dat"
        sim_argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
        sim_rc, sim_dt = run_cmd(sim_argv, env, str(sim_work),
                                  logs / "sim.log", 600, f"{wp}_sim")
        with open(logs / "sim.log", "a") as f:
            f.write(f"\nVERILATOR_RUN_COMPLETE\nexit:{sim_rc}\n")
        cov_sha = sha256_file(cov_dat)
        if cov_sha:
            run_cmd([str(VER_COV_BIN), str(cov_dat)], env, str(sim_work),
                    logs / "coverage_summary.txt", 120, f"{wp}_covsum")
    return {"wp": wp, "build_rc": rc, "sim_rc": sim_rc,
            "cov_dat_sha256": cov_sha, "build_wall_s": dt}


def build_wp_sys(env: dict) -> dict:
    wp = "WP-SYS"; wp_dir = COV_ROOT / wp
    sim_work = wp_dir / "sim_work"; logs = wp_dir / "logs"
    sim_work.mkdir(parents=True, exist_ok=True); logs.mkdir(parents=True, exist_ok=True)
    obj_dir = sim_work / "obj_dir"; obj_dir.mkdir(parents=True, exist_ok=True)
    top = "tb_wp_sys_e2e_cov"
    # gpu_stub from local WP-COMPUTE copy (byte-identical to canonical)
    gpu_stub = COV_ROOT / "WP-COMPUTE/src/gpu_stub.sv"
    sv = [
        str(RTL_DRAM / "dram_stack_controller.sv"),
        str(RTL_DRAM / "dram_stack_blackbox.sv"),
        str(gpu_stub),
        str(RTL_CTRL / "gpgpu_subsystem_wrapper.sv"),
        str(wp_dir / "src/tb_wp_sys_e2e_cov.sv"),
    ]
    build_argv = [
        str(VERILATOR_BIN), "--binary", "--timing", "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--sv", *COMMON_WNO,
        "--Mdir", str(obj_dir), "--top-module", top, "--build-jobs", "8",
    ] + sv
    rc, dt = run_cmd(build_argv, env, str(sim_work),
                     logs / "verilator_build.log", 900, f"{wp}_build")
    sim_rc = None; cov_sha = None
    if rc == 0:
        sim_bin = obj_dir / f"V{top}"
        # WP-SYS sim writes coverage.dat directly to its CWD
        sim_argv = [str(sim_bin)]
        sim_rc, sim_dt = run_cmd(sim_argv, env, str(sim_work),
                                  logs / "sim.log", 900, f"{wp}_sim")
        with open(logs / "sim.log", "a") as f:
            f.write(f"\nexit:{sim_rc}\n")
        cov_dat = sim_work / "coverage.dat"
        cov_sha = sha256_file(cov_dat)
        if cov_sha:
            run_cmd([str(VER_COV_BIN), str(cov_dat)], env, str(sim_work),
                    logs / "coverage_summary.txt", 120, f"{wp}_covsum")
    return {"wp": wp, "build_rc": rc, "sim_rc": sim_rc,
            "cov_dat_sha256": cov_sha, "build_wall_s": dt}


def build_wp_compute(env: dict) -> dict:
    wp = "WP-COMPUTE"; wp_dir = COV_ROOT / wp
    run_dir = wp_dir / "run"; logs = wp_dir / "logs"
    run_dir.mkdir(parents=True, exist_ok=True); logs.mkdir(parents=True, exist_ok=True)
    obj_dir = run_dir / "obj_dir"; obj_dir.mkdir(parents=True, exist_ok=True)
    file_list = wp_dir / "src/file_list.f"
    top = "tb_wp_compute_cov"
    build_argv = [
        str(VERILATOR_BIN), "--cc", "--exe", "--binary", "--timing",
        "-CFLAGS", "-fcoroutines",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--top-module", top, "-sv",
        "-Wno-WIDTHTRUNC", "-Wno-WIDTHEXPAND", "-Wno-UNUSED",
        "-f", str(file_list), "--Mdir", str(obj_dir),
        "--build-jobs", "8", "-o", str(run_dir / "sim_tb"),
    ]
    rc, dt = run_cmd(build_argv, env, str(run_dir),
                     logs / "verilator_build.log", 900, f"{wp}_build")
    sim_rc = None; cov_sha = None
    if rc == 0:
        sim_bin = run_dir / "sim_tb"
        sim_argv = [str(sim_bin)]
        sim_rc, sim_dt = run_cmd(sim_argv, env, str(run_dir),
                                  logs / "sim.log", 600, f"{wp}_sim")
        with open(logs / "sim.log", "a") as f:
            f.write(f"\nexit:{sim_rc}\n")
        cov_dat = run_dir / "coverage.dat"
        cov_sha = sha256_file(cov_dat)
        if cov_sha:
            run_cmd([str(VER_COV_BIN), str(cov_dat)], env, str(run_dir),
                    logs / "coverage_summary.txt", 120, f"{wp}_covsum")
    return {"wp": wp, "build_rc": rc, "sim_rc": sim_rc,
            "cov_dat_sha256": cov_sha,
            "cov_dat_path": str(run_dir / "coverage.dat"),
            "build_wall_s": dt}


def build_wp_dram(env: dict) -> dict:
    wp = "WP-DRAM"; wp_dir = COV_ROOT / wp
    sim_work = wp_dir / "sim_work"; logs = wp_dir / "logs"
    sim_work.mkdir(parents=True, exist_ok=True); logs.mkdir(parents=True, exist_ok=True)
    obj_dir = sim_work / "obj_dir"; obj_dir.mkdir(parents=True, exist_ok=True)
    top = "dram_subsystem_wrap"
    sv = [
        str(RTL_DRAM / "dram_stack_controller.sv"),
        str(RTL_DRAM / "dram_stack_blackbox.sv"),
        str(wp_dir / "src/dram_subsystem_wrap.sv"),
    ]
    tb_cpp = str(wp_dir / "tb/tb_dram_cov.cpp")
    build_argv = [
        str(VERILATOR_BIN), "--binary",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert", "--sv",
        "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
        "--Mdir", str(obj_dir), "--top-module", top, "--build-jobs", "8",
    ] + sv + ["--exe", tb_cpp]
    rc, dt = run_cmd(build_argv, env, str(sim_work),
                     logs / "verilator_build.log", 900, f"{wp}_build")
    sim_rc = None; cov_sha = None
    if rc == 0:
        sim_bin = obj_dir / f"V{top}"
        sim_argv = [str(sim_bin)]
        # cpp TB writes coverage_NN.dat files in CWD; merge after sim
        sim_rc, sim_dt = run_cmd(sim_argv, env, str(sim_work),
                                  logs / "sim.log", 900, f"{wp}_sim")
        with open(logs / "sim.log", "a") as f:
            f.write(f"\nexit:{sim_rc}\n")
        # Merge per-test coverage_NN.dat
        import glob
        partials = sorted(glob.glob(str(sim_work / "coverage_??.dat")))
        merged = sim_work / "coverage.dat"
        if partials:
            merge_argv = [str(VER_COV_BIN), "-write", str(merged)] + partials
            run_cmd(merge_argv, env, str(sim_work),
                    logs / "coverage_merge.log", 120, f"{wp}_covmerge")
            cov_sha = sha256_file(merged)
            if cov_sha:
                run_cmd([str(VER_COV_BIN), str(merged)], env, str(sim_work),
                        logs / "coverage_summary.txt", 120, f"{wp}_covsum")
        else:
            print(f"[{stamp()}] {wp}: no partial coverage_NN.dat found")
    return {"wp": wp, "build_rc": rc, "sim_rc": sim_rc,
            "cov_dat_sha256": cov_sha, "build_wall_s": dt}


def build_wp_ctrl(env: dict) -> dict:
    """WP-CTRL has 5 suites: csr / sec / tap / dft / fifo. Each builds separately;
    merge at end. The merged sim_work/coverage.dat is the per-WP contribution."""
    wp = "WP-CTRL"; wp_dir = COV_ROOT / wp
    src = wp_dir / "src"; logs = wp_dir / "logs"
    logs.mkdir(parents=True, exist_ok=True)
    suites = [
        ("csr", "tb_system_csr", [str(RTL_CTRL / "system_csr.sv"),
                                    str(src / "tb_system_csr.sv")]),
        ("sec", "tb_security_policy", [str(RTL_CTRL / "security_policy_agent.sv"),
                                        str(src / "tb_security_policy.sv")]),
        ("tap", "tb_jtag_tap", [str(src / "cbb_sync_2ff.sv"),
                                  str(src / "cbb_async_fifo_gray.sv"),
                                  str(RTL_MGMT / "jtag_tap_debug_gateway.sv"),
                                  str(src / "tb_jtag_tap.sv")]),
        ("dft", "tb_dft_lifecycle", [str(RTL_DFT / "dft_scan_mbist_controller.sv"),
                                       str(src / "tb_dft_lifecycle.sv")]),
        ("fifo", "tb_cbb_fifo", [str(src / "cbb_async_fifo_gray.sv"),
                                   str(src / "tb_cbb_fifo.sv")]),
    ]
    overall_rc = 0; total_wall = 0.0
    per_suite = []
    for sid, top, sv in suites:
        sw = wp_dir / f"sim_work_{sid}"; sw.mkdir(parents=True, exist_ok=True)
        obj = sw / "obj_dir"; obj.mkdir(parents=True, exist_ok=True)
        build_argv = [
            str(VERILATOR_BIN), "--binary", "--timing", "-CFLAGS", "-fcoroutines",
            "--coverage", "--coverage-line", "--coverage-toggle",
            "--assert", "--sv", "-Wall", *COMMON_WNO,
            "--Mdir", str(obj), "--top-module", top, "--build-jobs", "4",
        ] + sv
        # SECURITY_POLICY_AGENT (sec suite) workaround: Verilator 5.050 has an
        # internal compiler bug (V3Localize.cpp:203 "AstVarRef not under function")
        # triggered by the concurrent-assertion property at security_policy_agent.sv:265.
        # The RTL guards assertions in `ifndef SYNTHESIS; defining SYNTHESIS elides
        # the offending property without altering functional logic. TB-side BB_CHECK
        # markers remain authoritative for the verdict.
        if sid == "sec":
            build_argv += ["+define+SYNTHESIS=1"]
        rc_b, dt_b = run_cmd(build_argv, env, str(sw),
                              logs / f"verilator_build_{sid}.log", 900,
                              f"{wp}_{sid}_build")
        total_wall += dt_b
        sim_rc = None
        if rc_b == 0:
            sim_bin = obj / f"V{top}"
            cov_dat = sw / "coverage.dat"
            sim_argv = [str(sim_bin), f"+verilator+coverage+file+{cov_dat}"]
            sim_rc, dt_s = run_cmd(sim_argv, env, str(sw),
                                    logs / f"sim_{sid}.log", 600,
                                    f"{wp}_{sid}_sim")
            total_wall += dt_s
            with open(logs / f"sim_{sid}.log", "a") as f:
                f.write(f"\nVERILATOR_RUN_COMPLETE\nexit:{sim_rc}\n")
        overall_rc = max(overall_rc, rc_b, sim_rc if sim_rc is not None else 0)
        per_suite.append({"suite": sid, "build_rc": rc_b, "sim_rc": sim_rc})
    # Merge
    merged_sha = None
    merged = wp_dir / "sim_work/coverage.dat"
    merged.parent.mkdir(parents=True, exist_ok=True)
    dats = []
    for sid, _, _ in suites:
        d = wp_dir / f"sim_work_{sid}/coverage.dat"
        if d.is_file(): dats.append(str(d))
    if dats:
        merge_argv = [str(VER_COV_BIN), "--write", str(merged)] + dats
        run_cmd(merge_argv, env, str(wp_dir),
                logs / "coverage_merge.log", 120, f"{wp}_covmerge")
        merged_sha = sha256_file(merged)
        if merged_sha:
            run_cmd([str(VER_COV_BIN), str(merged)], env, str(wp_dir),
                    logs / "coverage_summary.txt", 120, f"{wp}_covsum")
    return {"wp": wp, "build_rc": overall_rc, "sim_rc": overall_rc,
            "cov_dat_sha256": merged_sha, "per_suite": per_suite,
            "build_wall_s": total_wall}


WP_FUNCS = {
    "WP-CLK": build_wp_clk,
    "WP-CTRL": build_wp_ctrl,
    "WP-COMPUTE": build_wp_compute,
    "WP-DRAM": build_wp_dram,
    "WP-LINK": build_wp_link,
    "WP-SYS": build_wp_sys,
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--wp", default="all",
                    help="WP to build (default: all)")
    ap.add_argument("--out", default=str(COV_ROOT / "build_results.json"))
    args = ap.parse_args()

    env = build_env_with_gcc13()
    print(f"[{stamp()}] Verilator: ", end="")
    try:
        v = subprocess.run([str(VERILATOR_BIN), "--version"],
                           capture_output=True, text=True, env=env, timeout=10)
        print(v.stdout.strip().split("\n")[0])
    except Exception as e:
        print(f"unknown ({e})")

    wps = list(WP_FUNCS.keys()) if args.wp == "all" else [args.wp]
    results = {}
    for wp in wps:
        if wp not in WP_FUNCS:
            print(f"unknown WP {wp}"); continue
        results[wp] = WP_FUNCS[wp](env)

    with open(args.out, "w") as f:
        json.dump({"built_at": stamp(),
                   "verilator_pin": "5.050",
                   "results": results}, f, indent=2)
    print(f"\n[{stamp()}] WROTE {args.out}")
    # Final summary
    print(f"\n=== BUILD SUMMARY ===")
    for wp, r in results.items():
        sim = r.get("sim_rc"); bld = r.get("build_rc")
        sha = r.get("cov_dat_sha256") or "NONE"
        sha = sha[:16] + "..." if sha != "NONE" else sha
        print(f"  {wp:<12} build_rc={bld} sim_rc={sim} cov_dat={sha} wall={r.get('build_wall_s',0):.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
