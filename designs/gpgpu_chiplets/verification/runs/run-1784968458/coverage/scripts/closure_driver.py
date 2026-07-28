#!/usr/bin/env python3
"""closure_driver.py - LANE A coverage closure scenario driver.

Compiles a closure scenario TB with Verilator (--binary --timing, --coverage),
runs it, captures coverage.dat, merges with the authority baseline, and reports
the coverage delta (line/branch/toggle) vs the C31 authority baseline.

Single Verilator build at a time (serialized per the LANE A brief).

Inputs (env):
  SCENARIO     - family name (e.g. axi_wide_payloads)
  TB_FILE      - absolute path to the TB .sv
  FILE_LIST    - absolute path to the file_list.f (C31 DUT bindings)
  TOP          - Verilator --top name (the TB module)
  AUTHORITY_DAT- absolute path to system_merged_C31_authority.dat
  OUT_DIR      - scenario work dir (under coverage/sim_work/<scenario>/)
  LABEL        - short label for marker grep
"""
from __future__ import annotations

import os
import sys
import shutil
import subprocess
import re
import json
import time
from pathlib import Path


def run(cmd, env=None, cwd=None, timeout=900):
    """Run command, return (rc, stdout, stderr)."""
    e = dict(os.environ)
    if env:
        e.update(env)
    try:
        p = subprocess.run(
            cmd,
            env=e,
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout,
            text=True,
        )
        return p.returncode, p.stdout
    except subprocess.TimeoutExpired as exc:
        return 124, (exc.stdout or "") + "\n[DRIVER] TIMEOUT\n"
    except Exception as exc:  # pragma: no cover - driver-level
        return 1, f"[DRIVER] EXCEPTION {exc}\n"


def parse_summary(text):
    """Parse `verilator_coverage` summary block into dict."""
    out = {}
    for metric in ("line", "toggle", "branch", "expr", "fsm_state", "fsm_arc"):
        m = re.search(
            rf"{metric}\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)", text
        )
        if m:
            out[metric] = {
                "pct": float(m.group(1)),
                "covered": int(m.group(2)),
                "total": int(m.group(3)),
            }
    return out


def main():
    scenario = os.environ.get("SCENARIO")
    tb_file = os.environ.get("TB_FILE")
    file_list = os.environ.get("FILE_LIST")
    top = os.environ.get("TOP", "tb")
    authority_dat = os.environ.get(
        "AUTHORITY_DAT",
        "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/coverage/system_merged_C31_authority.dat",
    )
    out_dir = Path(os.environ.get("OUT_DIR", f"/tmp/closure_{scenario}"))
    label = os.environ.get("LABEL", scenario)
    extra_args = os.environ.get("EXTRA_ARGS", "")
    sim_time_env = os.environ.get("SIM_TIME_NS", "20000")
    watchdog_ns = os.environ.get("WATCHDOG_NS", sim_time_env)

    if not scenario or not tb_file or not file_list:
        print("[DRIVER] Missing SCENARIO/TB_FILE/FILE_LIST", file=sys.stderr)
        return 2

    out_dir.mkdir(parents=True, exist_ok=True)
    obj_dir = out_dir / "obj_dir"
    obj_dir.mkdir(exist_ok=True)
    log_path = out_dir / "build_run.log"

    # Source gcc-toolset-13 first (needed for verilator --timing + coroutines).
    gcc_enable = "/opt/rh/gcc-toolset-13/enable"
    cad_env = "/home/s8/Babel/.claude/scripts/cadence_env.sh"

    verilator = "/home/s8/.local/bin/verilator"
    verilator_coverage = "/home/s8/.local/bin/verilator_coverage"

    # Build cmd: source gcc13 + verilator binary.
    # We pass SIM_TIME_NS via +define+ so the TB can size its watchdog.
    build_cmd = (
        f"source {gcc_enable} >/dev/null 2>&1; "
        f'set -o pipefail; '
        f'{verilator} --binary --timing -CFLAGS -fcoroutines '
        f'--cc --exe -Mdir {obj_dir} -top {top} --coverage '
        f'-Wno-MULTIDRIVEN -Wno-PINMISSING -Wno-WIDTH -Wno-UNOPTFLAT '
        f'-Wno-BLKANDNBLK -Wno-fatal -Wno-DECLFILENAME -Wno-UNUSED '
        f'-Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -Wno-PINCONNECTEMPTY '
        f'-Wno-IMPLICIT -Wno-LITENDIAN '
        f'-DFORMAL_SIM_BENCH=1 '
        f'+define+CLOSURE_WATCHDOG_NS={watchdog_ns} '
        f'{extra_args} '
        f'-f {file_list} {tb_file}'
    )

    print(f"[DRIVER] [{scenario}] building...", flush=True)
    t0 = time.time()
    rc, out = run(["bash", "-c", build_cmd], timeout=900)
    with open(log_path, "w") as fh:
        fh.write(f"=== BUILD ({scenario}) rc={rc} ===\n")
        fh.write(out)
    if rc != 0:
        print(f"[DRIVER] [{scenario}] BUILD FAILED rc={rc}", file=sys.stderr)
        # Emit a failure marker result file.
        result = {
            "scenario": scenario,
            "label": label,
            "build_rc": rc,
            "status": "BUILD_FAIL",
            "log": str(log_path),
        }
        (out_dir / "result.json").write_text(json.dumps(result, indent=2))
        return rc
    t1 = time.time()
    print(f"[DRIVER] [{scenario}] build OK ({t1-t0:.1f}s)", flush=True)

    # Locate produced binary.
    bin_name = "V" + top
    bin_path = obj_dir / bin_name
    if not bin_path.exists():
        # try lowercase variant
        bin_path = obj_dir / ("V" + top.lower())
    if not bin_path.exists():
        # Search.
        cands = sorted(obj_dir.glob("V*"))
        cands = [c for c in cands if c.is_file() and os.access(c, os.X_OK)]
        if cands:
            bin_path = cands[0]
    if not bin_path.exists():
        print(f"[DRIVER] [{scenario}] NO BINARY in {obj_dir}", file=sys.stderr)
        result = {"scenario": scenario, "label": label, "status": "NO_BINARY"}
        (out_dir / "result.json").write_text(json.dumps(result, indent=2))
        return 3

    print(f"[DRIVER] [{scenario}] running {bin_path.name}...", flush=True)
    run_rc, run_out = run(
        [str(bin_path), "+coverage_out=" + str(out_dir / f"coverage_{scenario}.dat")],
        timeout=900,
        cwd=str(out_dir),
    )
    with open(log_path, "a") as fh:
        fh.write(f"\n=== RUN ({scenario}) rc={run_rc} ===\n")
        fh.write(run_out)
    t2 = time.time()
    print(
        f"[DRIVER] [{scenario}] run done rc={run_rc} ({t2-t1:.1f}s)",
        flush=True,
    )

    # Coverage produced in obj_dir/logs/coverage.dat by default for --coverage.
    cov_candidates = [
        obj_dir / "logs" / "coverage.dat",
        out_dir / "coverage.dat",
        obj_dir / "coverage.dat",
    ]
    new_cov = None
    for c in cov_candidates:
        if c.exists() and c.stat().st_size > 0:
            new_cov = c
            break
    if new_cov is None:
        # Search wider.
        for c in obj_dir.rglob("coverage.dat"):
            if c.is_file() and c.stat().st_size > 0:
                new_cov = c
                break
    if new_cov is None:
        print(
            f"[DRIVER] [{scenario}] NO coverage.dat produced",
            file=sys.stderr,
        )
        result = {
            "scenario": scenario,
            "label": label,
            "build_rc": rc,
            "run_rc": run_rc,
            "status": "NO_COVERAGE",
            "log": str(log_path),
        }
        (out_dir / "result.json").write_text(json.dumps(result, indent=2))
        return 4

    # Move scenario coverage to a stable path.
    scenario_dat = out_dir / f"coverage_{scenario}.dat"
    shutil.copyfile(new_cov, scenario_dat)

    # Merge: authority + scenario.
    merged_dat = out_dir / "merged_with_authority.dat"
    m_rc, m_out = run(
        [
            verilator_coverage,
            "--write",
            str(merged_dat),
            str(authority_dat),
            str(scenario_dat),
        ],
        timeout=120,
    )
    if m_rc != 0:
        print(
            f"[DRIVER] [{scenario}] MERGE FAILED rc={m_rc}: {m_out}",
            file=sys.stderr,
        )

    # Measure: parse authority + merged summaries.
    a_rc, a_out = run([verilator_coverage, authority_dat], timeout=120)
    n_rc, n_out = run([verilator_coverage, str(scenario_dat)], timeout=120)
    m2_rc, m2_out = run([verilator_coverage, str(merged_dat)], timeout=120)

    authority_sum = parse_summary(a_out)
    scenario_sum = parse_summary(n_out)
    merged_sum = parse_summary(m2_out)

    delta = {}
    for metric, base in authority_sum.items():
        if metric in merged_sum:
            delta[metric] = {
                "covered_delta": merged_sum[metric]["covered"]
                - base["covered"],
                "pct_delta": round(
                    merged_sum[metric]["pct"] - base["pct"], 2
                ),
            }

    result = {
        "scenario": scenario,
        "label": label,
        "build_rc": rc,
        "run_rc": run_rc,
        "merge_rc": m_rc,
        "build_time_s": round(t1 - t0, 1),
        "run_time_s": round(t2 - t1, 1),
        "status": "OK",
        "authority_summary": authority_sum,
        "scenario_summary": scenario_sum,
        "merged_summary": merged_sum,
        "delta_vs_authority": delta,
        "scenario_dat": str(scenario_dat),
        "merged_dat": str(merged_dat),
        "log": str(log_path),
    }
    (out_dir / "result.json").write_text(json.dumps(result, indent=2))

    # Stdout summary for the caller.
    print("=" * 70, flush=True)
    print(f"[DRIVER] [{scenario}] result:", flush=True)
    print(json.dumps(delta, indent=2), flush=True)
    print("=" * 70, flush=True)

    return 0 if run_rc == 0 else run_rc


if __name__ == "__main__":
    sys.exit(main())
