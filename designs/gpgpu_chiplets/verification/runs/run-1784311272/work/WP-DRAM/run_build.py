#!/home/s8/Babel/.venv/bin/python
"""run_build.py — WP-DRAM Verilator build+sim driver (run-1784311272, RTL-C-0012).

Coverage instrumentation: --coverage --coverage-line --coverage-toggle.
Coverage API: C++ contextp->coveragep()->write("coverage_NN.dat") per test context.
Merged at end via verilator_coverage -write coverage.dat.

Runs BOTH testbenches:
  1. tb_dram_rtlc0012.cpp  — new comprehensive C++ TB (OBL-1..15 + D001a/b/c/d + 8W-a/b + NBA-col)
  2. (legacy tb_dram_cov.cpp is subsumed; all 16 original tests are in tb_dram_rtlc0012.cpp)

Negative mutation tests run after main suite; write logs/mutation_results.json.

gcc-toolset-13 required for --timing + -fcoroutines (see memory: verilator_timing_gcc13_recipe).
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

BABEL_ROOT   = Path("/home/s8/Babel")
WORK_DIR     = BABEL_ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784311272/work/WP-DRAM"
RTL_DIR      = BABEL_ROOT / "designs/gpgpu_chiplets/rtl/dram"
SRC_DIR      = WORK_DIR / "src"
TB_DIR       = WORK_DIR / "tb"
SIM_WORK     = WORK_DIR / "sim_work"
LOG_DIR      = WORK_DIR / "logs"

VERILATOR_BIN = Path("/home/s8/.local/bin/verilator")
VER_COV_BIN   = Path("/home/s8/.local/bin/verilator_coverage")
GCC13_ENABLE  = Path("/opt/rh/gcc-toolset-13/enable")

TOP_MODULE = "dram_subsystem_wrap"
SIM_BIN    = SIM_WORK / "obj_dir" / f"V{TOP_MODULE}"

SV_SOURCES = [
    str(RTL_DIR / "dram_stack_controller.sv"),
    str(RTL_DIR / "dram_stack_blackbox.sv"),
    str(SRC_DIR / "dram_subsystem_wrap.sv"),
]
TB_CPP = str(TB_DIR / "tb_dram_rtlc0012.cpp")

# Mutation test definitions
# Each mutation: (label, file_to_patch, search_str, replacement_str)
MUTATIONS = [
    {
        "id":    "MUT-A",
        "desc":  "Revert slot-metadata write — comment out txn_id_q assignment",
        "file":  str(RTL_DIR / "dram_stack_controller.sv"),
        "search":  "                txn_id_q[free_slot]          <= aw_id_q;",
        "replace": "                // MUT-A: txn_id_q[free_slot]  <= aw_id_q; // MUTANT",
        "expect_fail_test": "OBL_D001_TXN_METADATA_CAPTURE",
    },
    {
        "id":    "MUT-B",
        "desc":  "Restore wrong 8W count guard — replace < 4'd8 with free_slot_valid",
        "file":  str(RTL_DIR / "dram_stack_controller.sv"),
        "search":  "                         && !aw_pend_q && free_slot_valid && (wr_pending_count_q < 4'd8);",
        "replace": "                         && !aw_pend_q && free_slot_valid && free_slot_valid; // MUT-B",
        "expect_fail_test": "OBL_8W_WRITE_CAP",
    },
    {
        "id":    "MUT-C",
        "desc":  "Restore NBA collision — inject a separate write to wr_pending_count_q",
        "file":  str(RTL_DIR / "dram_stack_controller.sv"),
        "search":  "            // alloc && free simultaneously: net 0, no NBA needed (counter holds)",
        "replace": "            // MUT-C: inject duplicate NBA\n            if (alloc_wr_this_cycle) wr_pending_count_q <= wr_pending_count_q + 4'h1; // MUTANT",
        "expect_fail_test": "OBL_NBA_COL_SIMULTANEOUS",
    },
]


def stamp() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def run_cmd(argv: list, env: dict, cwd: str, log_path: Path,
            timeout_s: int = 600, label: str = "") -> int:
    print(f"[{stamp()}] {label}: {' '.join(str(a) for a in argv[:4])} ...")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    with open(log_path, "w") as flog:
        try:
            proc = subprocess.run(
                [str(a) for a in argv], env=env, cwd=str(cwd),
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                timeout=timeout_s, text=True,
            )
            flog.write(proc.stdout or "")
            sys.stdout.write(proc.stdout or "")
            rc = proc.returncode
        except subprocess.TimeoutExpired:
            flog.write(f"\nTIMEOUT after {timeout_s}s\n")
            print(f"[{stamp()}] TIMEOUT")
            rc = 124
    print(f"[{stamp()}] {label}: rc={rc}")
    return rc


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
                if k in ("PATH", "LD_LIBRARY_PATH", "CC", "CXX", "CPP",
                         "GCC_TOOLSET_VERSION", "MANPATH", "PKG_CONFIG_PATH"):
                    env[k] = v
        print(f"[{stamp()}] gcc-toolset-13 activated")
    else:
        print(f"[{stamp()}] WARNING: gcc-toolset-13 not found; using default GCC")
    return env


def do_build(env: dict, obj_dir: Path | None = None, tb_cpp: str | None = None,
             extra_sv: list | None = None) -> int:
    """Build Verilator binary.  obj_dir / tb_cpp override allow mutation builds."""
    if obj_dir is None:
        obj_dir = SIM_WORK / "obj_dir"
    if tb_cpp is None:
        tb_cpp = TB_CPP
    sv_sources = SV_SOURCES if not extra_sv else extra_sv
    obj_dir.mkdir(parents=True, exist_ok=True)

    argv = [
        str(VERILATOR_BIN),
        "--binary",
        "--coverage", "--coverage-line", "--coverage-toggle",
        "--assert", "--sv",
        "--Mdir", str(obj_dir),
        "--top-module", TOP_MODULE,
        "--build-jobs", "8",
        "-Wno-UNUSED", "-Wno-UNDRIVEN", "-Wno-WIDTH",
    ]
    argv += sv_sources
    argv += ["--exe", tb_cpp]

    return run_cmd(argv, env=env, cwd=str(SIM_WORK),
                   log_path=LOG_DIR / "verilator_build.log",
                   timeout_s=600, label="verilator_build")


def do_sim(env: dict, sim_bin: Path | None = None,
           log_label: str = "sim") -> tuple[int, str]:
    """Run simulation; return (rc, log_text)."""
    if sim_bin is None:
        sim_bin = SIM_BIN
    if not sim_bin.is_file():
        print(f"[{stamp()}] ERROR: sim binary not found: {sim_bin}")
        return 1, ""

    log_p = LOG_DIR / f"{log_label}.log"
    rc = run_cmd([str(sim_bin)], env=env, cwd=str(SIM_WORK),
                 log_path=log_p, timeout_s=600, label=log_label)
    with open(log_p, "a") as f:
        f.write(f"\nexit:{rc}\n")
    log_text = log_p.read_text(errors="replace") if log_p.is_file() else ""
    return rc, log_text


def do_merge_coverage(env: dict) -> int:
    """Merge per-test coverage_NN.dat files into coverage.dat."""
    import glob
    partial = sorted(glob.glob(str(SIM_WORK / "coverage_??.dat")))
    if not partial:
        print(f"[{stamp()}] WARNING: no partial coverage_NN.dat files found")
        return 1
    merged = SIM_WORK / "coverage.dat"
    argv = [str(VER_COV_BIN), "-write", str(merged)] + partial
    print(f"[{stamp()}] merging {len(partial)} partial coverage files -> coverage.dat")
    rc = run_cmd(argv, env=env, cwd=str(SIM_WORK),
                 log_path=LOG_DIR / "coverage_merge.log",
                 timeout_s=60, label="verilator_coverage_merge")
    if rc == 0 and merged.is_file():
        print(f"[{stamp()}] coverage.dat written ({merged.stat().st_size} bytes)")
    return rc


def do_coverage(env: dict) -> None:
    cov_dat = SIM_WORK / "coverage.dat"
    if not cov_dat.is_file() or cov_dat.stat().st_size == 0:
        print(f"[{stamp()}] WARNING: coverage.dat missing or empty — skipping report")
        return
    cov_out = LOG_DIR / "coverage_summary.txt"
    argv = [str(VER_COV_BIN), str(cov_dat)]
    run_cmd(argv, env=env, cwd=str(SIM_WORK),
            log_path=cov_out, timeout_s=60, label="verilator_coverage")


def apply_mutation(m: dict) -> bool:
    """Apply a mutation to the target file. Returns True if applied."""
    path = Path(m["file"])
    text = path.read_text()
    if m["search"] not in text:
        print(f"[{stamp()}] MUT {m['id']}: search string NOT FOUND — skipping")
        return False
    new_text = text.replace(m["search"], m["replace"], 1)
    path.write_text(new_text)
    print(f"[{stamp()}] MUT {m['id']}: applied to {path.name}")
    return True


def revert_mutation(m: dict) -> None:
    """Revert a mutation by restoring original text."""
    path = Path(m["file"])
    text = path.read_text()
    new_text = text.replace(m["replace"], m["search"], 1)
    path.write_text(new_text)
    print(f"[{stamp()}] MUT {m['id']}: reverted")


def run_mutation_tests(env: dict) -> dict:
    """Run 3 negative mutations. Returns dict of {mut_id: 'caught'|'missed'|'build_error'}."""
    results: dict[str, str] = {}

    mut_work = SIM_WORK / "mut_work"
    mut_work.mkdir(parents=True, exist_ok=True)

    for m in MUTATIONS:
        mut_id = m["id"]
        print(f"\n[{stamp()}] === MUTATION {mut_id}: {m['desc']} ===")

        # Apply mutation
        applied = apply_mutation(m)
        if not applied:
            results[mut_id] = "skipped_no_match"
            continue

        try:
            # Build with mutation
            obj_dir = mut_work / f"obj_dir_{mut_id}"
            build_rc = do_build(env, obj_dir=obj_dir)
            if build_rc != 0:
                print(f"[{stamp()}] MUT {mut_id}: build FAILED (mutation may have broken syntax)")
                results[mut_id] = "build_error"
                continue

            # Run sim
            sim_bin = obj_dir / f"V{TOP_MODULE}"
            # Clean up partial coverage files from prior runs
            for f in SIM_WORK.glob("coverage_??.dat"):
                f.unlink(missing_ok=True)

            sim_rc, log_text = do_sim(env, sim_bin=sim_bin, log_label=f"sim_{mut_id}")

            # Check if the expected test FAILED
            expect_test = m.get("expect_fail_test", "")
            fail_marker  = f"BB_TEST_END verdict=fail"
            # Look for the specific test's fail marker
            test_end_str = f"test_id={expect_test}"
            found_fail = False
            for line in log_text.splitlines():
                if fail_marker in line and test_end_str in line:
                    found_fail = True
                    break
            # Also accept if sim rc != 0 and SOME_TESTS_FAIL is present
            if not found_fail and sim_rc != 0 and "SOME_TESTS_FAIL" in log_text:
                found_fail = True

            if found_fail:
                print(f"[{stamp()}] MUT {mut_id}: CAUGHT (expected test failed)")
                results[mut_id] = "caught"
            else:
                print(f"[{stamp()}] MUT {mut_id}: MISSED (sim passed despite mutation)")
                results[mut_id] = "missed"

        finally:
            revert_mutation(m)
            # Verify revert
            text_after = Path(m["file"]).read_text()
            if m["search"] in text_after and m["replace"] not in text_after:
                print(f"[{stamp()}] MUT {mut_id}: revert verified")
            else:
                print(f"[{stamp()}] MUT {mut_id}: WARNING revert may be incomplete")

    return results


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--build-only",    action="store_true")
    ap.add_argument("--sim-only",      action="store_true")
    ap.add_argument("--no-cov",        action="store_true")
    ap.add_argument("--no-mutations",  action="store_true",
                    help="skip negative mutation tests")
    args = ap.parse_args()

    LOG_DIR.mkdir(parents=True, exist_ok=True)
    SIM_WORK.mkdir(parents=True, exist_ok=True)

    env = build_env_with_gcc13()

    # --- Build ---
    if not args.sim_only:
        rc = do_build(env)
        if rc != 0:
            print(f"[{stamp()}] BUILD FAILED rc={rc}")
            return rc
    if args.build_only:
        return 0

    # --- Sim ---
    # Clean up prior partial coverage files
    for f in SIM_WORK.glob("coverage_??.dat"):
        f.unlink(missing_ok=True)

    sim_rc, _ = do_sim(env)
    if not args.no_cov:
        do_merge_coverage(env)
        do_coverage(env)

    # --- Negative mutation tests ---
    if not args.no_mutations and sim_rc == 0:
        print(f"\n[{stamp()}] === Running negative mutation tests ===")
        mut_results = run_mutation_tests(env)
        mut_path = LOG_DIR / "mutation_results.json"
        with open(mut_path, "w") as f:
            json.dump(mut_results, f, indent=2)
        print(f"[{stamp()}] mutation_results: {mut_results}")
        print(f"[{stamp()}] mutation_results.json -> {mut_path}")

        # Rebuild original after mutations
        print(f"\n[{stamp()}] Rebuilding original RTL-C-0012 after mutations ...")
        for f in SIM_WORK.glob("coverage_??.dat"):
            f.unlink(missing_ok=True)
        rebuild_rc = do_build(env)
        if rebuild_rc != 0:
            print(f"[{stamp()}] WARNING: final rebuild failed rc={rebuild_rc}")
    elif not args.no_mutations and sim_rc != 0:
        print(f"[{stamp()}] Main sim FAILED (rc={sim_rc}); skipping mutation tests")
        mut_path = LOG_DIR / "mutation_results.json"
        with open(mut_path, "w") as f:
            json.dump({"skipped": "main_sim_failed"}, f)

    return sim_rc


if __name__ == "__main__":
    sys.exit(main())
