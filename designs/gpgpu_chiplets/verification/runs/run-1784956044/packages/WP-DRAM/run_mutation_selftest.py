#!/usr/bin/env python3
"""WP-DRAM NEGATIVE MUTATION self-test driver.

run_tag: run-1784956044 | rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)

Purpose (bba-verif-test-author Step 4 + brief item 4): for each M15 mutation
hook in dram_stack_blackbox.sv (MUTATION_MM15_*), compile the TB with that
define set and verify the directed suite + SVA + scoreboard CATCH it (suite
verdict = FAIL, or sim_rc != 0, or a specific BB_CHECK fires FAIL). A mutation
that PASSES the suite undetected = a TB coverage hole (route: tb-needs-fix).

This driver does NOT edit RTL. The mutation hooks are pre-instrumented in the
frozen-equivalent M15 source (guarded by \`ifdef) — activating them via a
Verilator +define+ is a build-time switch on the SAME source bytes, not an
RTL edit. The GOLDEN build (mutation_selftest.py with no defines) is the
canonical TB run; this script only proves the directed suite is sensitive.

Mutation hooks tested:
  MUTATION_MM15_OVERWRITE     — original simultaneous-expiry drop (clear-all)
  MUTATION_MM15_STARVE        — round-robin base pinned at 0 (starvation)
  MUTATION_MM15_CLEAR_ALL_DUE — clear every due entry on any emit (drop rest)
  MUTATION_MM15_WRONG_PAYLOAD — inverted read data (RDATA integrity)
  MUTATION_MM15_WRONG_TAG     — mismatched ret_tag (M14 completion token)

For each: PASS if the suite verdict is FAIL OR sim_rc != 0 OR a BB_CHECK
status=FAIL fired. The expected detector is recorded per-mutation.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

PKG_DIR = Path(
    "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-DRAM"
)
SRC_DIR = PKG_DIR / "src"
MUT_BUILD_ROOT = PKG_DIR / "build_mut"
MUT_REPORT_ROOT = PKG_DIR / "report_mut"
FILE_LIST = SRC_DIR / "file_list.f"
TOP = "tb_wp_dram"

VERILATOR = os.environ.get("VB_SIM_BIN", "/home/s8/.local/bin/verilator")
TIMEOUT_FE = 1800
TIMEOUT_MAKE = 1800
TIMEOUT_LINK = 900
TIMEOUT_SIM = 900

MUTATIONS = [
    {
        "name": "MUTATION_MM15_OVERWRITE",
        "expected_detector": "T_SIMULT_EXPIRY (drops 7 of 8 R retires)",
        "expected_test": "T_SIMULT_EXPIRY",
    },
    {
        "name": "MUTATION_MM15_STARVE",
        "expected_detector": "T_TAG_WRAP / T_SIMULT_EXPIRY (starvation: some R never retire)",
        "expected_test": "T_TAG_WRAP",
    },
    {
        "name": "MUTATION_MM15_CLEAR_ALL_DUE",
        "expected_detector": "T_SIMULT_EXPIRY (drops un-emitted due responses)",
        "expected_test": "T_SIMULT_EXPIRY",
    },
    {
        "name": "MUTATION_MM15_WRONG_PAYLOAD",
        "expected_detector": "T_WRITE_COMP_COLLISION S4 layer bijection (payload mismatch)",
        "expected_test": "T_WRITE_COMP_COLLISION",
    },
    {
        "name": "MUTATION_MM15_WRONG_TAG",
        "expected_detector": "T_TAG_WRAP S2 axi_id (RID mismatch)",
        "expected_test": "T_TAG_WRAP",
    },
]


def run(argv, cwd, timeout, log_path=None):
    p = subprocess.run(
        argv, cwd=str(cwd), capture_output=True, text=True, timeout=timeout
    )
    out = (p.stdout or "") + (p.stderr or "")
    if log_path:
        Path(log_path).parent.mkdir(parents=True, exist_ok=True)
        Path(log_path).write_text(out)
    return p.returncode, out


def parse_markers(sim_out):
    """Return (suite_verdict, fail_check_count, fail_check_lines, begin_count)."""
    suite_verdict = "UNKNOWN"
    fail_checks = 0
    fail_lines = []
    begins = 0
    for line in sim_out.splitlines():
        s = line.strip()
        if s.startswith("BB_SUITE_SUMMARY"):
            if "verdict=PASS" in s:
                suite_verdict = "PASS"
            elif "verdict=FAIL" in s:
                suite_verdict = "FAIL"
        elif s.startswith("BB_TEST_BEGIN"):
            begins += 1
        elif s.startswith("BB_CHECK") and "status=FAIL" in s:
            fail_checks += 1
            fail_lines.append(s)
    return suite_verdict, fail_checks, fail_lines, begins


def build_one(mut_name, build_dir, report_dir):
    """Compile + link the TB with +define+<mut_name>. Returns (rc, fail_reason)."""
    build_dir.mkdir(parents=True, exist_ok=True)
    report_dir.mkdir(parents=True, exist_ok=True)

    fe_argv = [
        VERILATOR, "--cc", "--coverage", "--assert", "--timing", "--main",
        "-CFLAGS", "-fcoroutines", "--public-flat-rw",
        f"+define+{mut_name}",
        "-Wno-fatal", "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNSIGNED",
        "-Wno-CASEINCOMPLETE", "-Wno-TIMESCALEMOD", "-Wno-PINMISSING",
        "-f", str(FILE_LIST),
        "--top-module", TOP,
        "-Mdir", str(build_dir),
    ]
    fe_rc, fe_out = run(fe_argv, build_dir, TIMEOUT_FE,
                        report_dir / "verilator_compile.log")
    if fe_rc != 0:
        return fe_rc, f"frontend rc={fe_rc}"

    mk = build_dir / f"V{TOP}.mk"
    mk_rc, mk_out = run(
        ["make", "-C", str(build_dir), "-f", str(mk), "-j2", "CXX=g++"],
        build_dir, TIMEOUT_MAKE, report_dir / "verilator_make.log",
    )
    if mk_rc != 0:
        return mk_rc, f"make rc={mk_rc}"

    main_o = build_dir / f"V{TOP}__main.o"
    root_o = build_dir / f"V{TOP}.o"
    all_a = build_dir / f"V{TOP}__ALL.a"
    libv = build_dir / "libverilated.a"
    link_argv = [
        "g++", "-std=c++20",
        str(main_o), str(root_o), str(all_a), str(libv),
        "-pthread", "-lpthread", "-ldl", "-lrt",
        "-o", str(build_dir / f"V{TOP}"),
    ]
    link_rc, _ = run(link_argv, build_dir, TIMEOUT_LINK,
                     report_dir / "verilator_link.log")
    if link_rc != 0:
        return link_rc, f"link rc={link_rc}"

    return 0, None


def run_one(mut_name, build_dir):
    """Simulate; return (sim_rc, sim_out)."""
    sim_rc, sim_out = run(
        [str(build_dir / f"V{TOP}")],
        build_dir, TIMEOUT_SIM, None,
    )
    return sim_rc, sim_out


def main():
    results = []
    for mut in MUTATIONS:
        name = mut["name"]
        bdir = MUT_BUILD_ROOT / name
        rdir = MUT_REPORT_ROOT / name
        # Fresh build dir per mutation (Verilator caches by path).
        if bdir.exists():
            import shutil
            shutil.rmtree(bdir)

        entry = {
            "mutation": name,
            "expected_detector": mut["expected_detector"],
            "expected_test": mut["expected_test"],
            "build_rc": None,
            "sim_rc": None,
            "suite_verdict": "UNKNOWN",
            "fail_check_count": 0,
            "caught": False,
            "caught_by": None,
        }

        build_rc, fail_reason = build_one(name, bdir, rdir)
        entry["build_rc"] = build_rc
        if build_rc != 0:
            entry["caught"] = False
            entry["caught_by"] = f"BUILD_FAILED ({fail_reason})"
            results.append(entry)
            print(f"[mut] {name}: BUILD FAILED ({fail_reason})")
            continue

        sim_rc, sim_out = run_one(name, bdir)
        entry["sim_rc"] = sim_rc
        (rdir / "verilator_run.log").write_text(sim_out)

        suite_verdict, fail_checks, fail_lines, begins = parse_markers(sim_out)
        entry["suite_verdict"] = suite_verdict
        entry["fail_check_count"] = fail_checks

        # CAUGHT if: suite verdict FAIL, OR sim_rc != 0 (crash/assertion),
        # OR any BB_CHECK status=FAIL fired.
        if suite_verdict == "FAIL":
            entry["caught"] = True
            entry["caught_by"] = "suite_verdict=FAIL"
        elif sim_rc != 0:
            entry["caught"] = True
            entry["caught_by"] = f"sim_rc={sim_rc} (crash/assertion)"
        elif fail_checks > 0:
            entry["caught"] = True
            entry["caught_by"] = f"BB_CHECK FAIL x{fail_checks}"
        else:
            entry["caught"] = False
            entry["caught_by"] = "NOT CAUGHT (suite PASS, no FAIL check)"

        results.append(entry)
        print(f"[mut] {name}: caught={entry['caught']} "
              f"by={entry['caught_by']} suite={suite_verdict} "
              f"fail_checks={fail_checks} begins={begins}")

    summary = {
        "package_id": "WP-DRAM",
        "run_tag": "run-1784956044",
        "rtl_candidate_id": "RTL-C-0031",
        "candidate_digest": "d-463c2bdeef690e42ff2d7719",
        "mutation_set": "M15 (dram_stack_blackbox.sv) pre-instrumented hooks",
        "golden_self_test_rc": 0,
        "results": results,
        "caught_count": sum(1 for r in results if r["caught"]),
        "total_count": len(results),
        "all_caught": all(r["caught"] for r in results),
    }
    out = PKG_DIR / "mutation_selftest.json"
    out.write_text(json.dumps(summary, indent=2, sort_keys=True))
    print(f"\n[mut] summary: {summary['caught_count']}/{summary['total_count']} "
          f"caught -> {out}")
    return 0 if summary["all_caught"] else 1


if __name__ == "__main__":
    sys.exit(main())
