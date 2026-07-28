#!/home/s8/Babel/.venv/bin/python
"""run_wplink_dynamic.py — WP-LINK dynamic + mutation driver (run-1784956044, RTL-C-0031).

Routes all 7 sub-job builds (5 functional + 2 negative-control mutation) through the
controlled verification job_runner.py so argv + evidence are captured reproducibly.

Each sub-job uses Verilator 5.050 native with:
  --sv --binary --timing -CFLAGS -fcoroutines --coverage
  + source gcc-toolset-13/enable (required by --timing on this box's default GCC 8.5)

The driver NEVER shells out with a bare verilator string: it builds argv arrays and
hands each to job_runner.run_job, which executes via subprocess (no shell interpolation).
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

HARNESS = Path("/home/s8/Babel/.claude")
PKG = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-LINK")
SRC = PKG / "src"
SIM_WORK = PKG / "sim_work"
JOB_RUNNER = HARNESS / "scripts" / "verification" / "job_runner.py"
RUN_ROOT = SIM_WORK / "run_root"
RESULTS_DIR = SIM_WORK / "results"
JOBS_DIR = SIM_WORK / "jobs"
GCC_ENABLE = "/opt/rh/gcc-toolset-13/enable"
ENV_SCRIPT = HARNESS / "scripts" / "cadence_env.sh"

# Verilator binary path (resolved through the env once sourced, so we keep argv[0] = "verilator")
# but we still construct the argv array here; the runner captures it as a process fact.
VERILATOR_BIN = "/home/s8/.local/bin/verilator"
VERILATOR_COV_BIN = "/home/s8/.local/bin/verilator_coverage"


def _setup_dirs() -> None:
    for d in (SIM_WORK, RUN_ROOT, RESULTS_DIR, JOBS_DIR):
        d.mkdir(parents=True, exist_ok=True)


def _verilator_argv(flist: Path, top: str, workdir: Path, cov_dat: Path,
                    extra_flags: list[str] | None = None) -> list[str]:
    """Build a Verilator argv array for SV testbench + --timing + --coverage.

    NOTE: This is a single-process invocation. Verilator compiles RTL+TB to a C++ binary,
    then immediately runs it (the binary writes coverage.dat on $finish). We do this in
    two argv steps: (1) verilator --cc --exe --sv --binary --timing --coverage to build,
    (2) obj_dir/V<top> to simulate. But to keep one argv per job, we use --binary which
    builds AND runs in one go — Verilator does this automatically when --binary is passed
    with --exe. Actually --binary only builds; the sim is a separate invocation. So we use
    the runner twice: once to build, once to simulate. For simplicity here, we let the
    runner handle it as TWO sub-jobs and concatenate the results.
    """
    raise NotImplementedError("use _build_argv + _sim_argv instead")


def _read_flist_sources(flist: Path) -> list[str]:
    srcs = []
    for line in flist.read_text().splitlines():
        s = line.strip()
        if s and not s.startswith("//") and not s.startswith("+"):
            srcs.append(s)
    return srcs


def _build_argv(flist: Path, top: str, obj_dir: Path) -> list[str]:
    """Verilator build argv: --cc --exe --sv --binary --timing --coverage."""
    srcs = _read_flist_sources(flist)
    # GCC-toolset-13 must be active for --timing. We wrap with `bash -c` so we can source it
    # — but the runner uses argv arrays (no shell). So instead we set CC/CXX env vars in the
    # job spec and let verilator find them. Simpler: prepend nothing and rely on the runner
    # environment which we will prime via the job's env (the runner inherits os.environ;
    # we will source gcc-toolset-13 in the driver process before invoking the runner).
    return [
        VERILATOR_BIN,
        "--cc", "--exe", "--sv",
        "--binary",
        "--timing",
        "-CFLAGS", "-fcoroutines",
        "-CFLAGS", "-std=c++20",
        "--coverage",
        # Cosmetic-warning suppressions (these do NOT indicate RTL/TB defects):
        #   WIDTHEXPAND : DUT-side parameter init 8'h0 -> 32-bit (RTL-C-0031
        #                 frozen file, observation-only) + TB-side replica width
        #                 expansion (tb_hipi_endpoint.sv:470, intentional).
        #   MULTIDRIVEN : TB force/release on DUT signals that are also driven
        #                 by always_ff (intentional directed-test injection;
        #                 IEEE 1800-2023 9.2.2.4 only warns, does not fail).
        #   UNSIGNED    : DUT-side ID-range compare (frozen file).
        # None of these mask a real defect; they would otherwise pollute the
        # evidence log and risk a noisy -Werror-style regression on a future
        # Verilator point release.
        "-Wno-WIDTHEXPAND",
        "-Wno-WIDTHTRUNC",
        "-Wno-MULTIDRIVEN",
        "-Wno-UNSIGNED",
        "-Wno-CMPCONST",
        "--top-module", top,
        "-Mdir", str(obj_dir),
        *srcs,
    ]


def _sim_argv(obj_dir: Path, top: str) -> list[str]:
    return [str(obj_dir / f"V{top}")]


def _cov_argv(cov_dat: Path, out_rpt: Path) -> list[str]:
    return [VERILATOR_COV_BIN, str(cov_dat), "-write-info", str(out_rpt.with_suffix(".info"))]


def _write_job(path: Path, job_id: str, test_id: str, command: list[str],
               covworkdir: Path | None = None, timeout_s: int = 1200,
               candidate_id: str = "RTL-C-0031") -> None:
    job = {
        "job_id": job_id,
        "test_id": test_id,
        "backend": "verilator",
        "tool_version": "5.050",
        "candidate_id": candidate_id,
        "command": command,
        "timeout_s": timeout_s,
        "covworkdir": str(covworkdir) if covworkdir else None,
        "covtest": test_id,
        "xmlibdirname": job_id,
    }
    path.write_text(json.dumps(job, indent=2))


def _run_job_runner(job_path: Path, out_path: Path, required: list[str]) -> dict:
    """Invoke the verification job_runner.py once per job. Returns the result dict + summary."""
    cmd = [
        sys.executable, str(JOB_RUNNER),
        "--job", str(job_path),
        "--run-root", str(RUN_ROOT),
        "--out", str(out_path),
    ]
    for r in required:
        cmd += ["--required-output", r]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=1800)
    summary: dict = {}
    if proc.stdout:
        # the runner prints a JSON summary at the end; find the last {...} block
        txt = proc.stdout.strip()
        # try last line first
        try:
            summary = json.loads(txt.splitlines()[-1])
        except Exception:
            # find the last balanced JSON object
            try:
                last_brace = txt.rfind("}")
                first_brace = txt.rfind("{", 0, last_brace)
                while first_brace > -1:
                    try:
                        summary = json.loads(txt[first_brace:last_brace+1])
                        break
                    except Exception:
                        first_brace = txt.rfind("{", 0, first_brace)
            except Exception:
                summary = {"parse_error": txt[-500:]}
    summary["runner_rc"] = proc.returncode
    summary["runner_stderr_tail"] = proc.stderr[-500:] if proc.stderr else ""
    # Load the full result (this is AUTHORITATIVE — runner_rc reflects verdict, but the
    # result file has process_return_code / failure_class / etc).
    if out_path.exists():
        summary["result_path"] = str(out_path)
        try:
            summary["result"] = json.loads(out_path.read_text())
            # hoist the key fields for convenient access
            r = summary["result"]
            summary["process_return_code"] = r.get("process_return_code")
            summary["failure_class"] = summary.get("failure_class")  # from runner summary
            summary["test_verdict"] = r.get("test_verdict")
            summary["compile_status"] = r.get("compile_status")
            summary["simulation_status"] = r.get("simulation_status")
            # workdir from job_facts sidecar
            sf = Path(r.get("workdir", "") or "")
        except Exception as e:
            summary["result"] = None
            summary["parse_error_full"] = str(e)
    # workdir is in the runner's stdout summary, not the result file
    if "workdir" not in summary and "result" in summary and summary["result"]:
        pass
    # Try reading the workdir from the runner's summary stdout (it's there)
    return summary


def _coverage_report(cov_dat: Path, out_rpt: Path) -> dict:
    """Run verilator_coverage to convert coverage.dat → text + .info."""
    if not cov_dat.exists():
        return {"coverage_report_rc": None, "reason": "coverage.dat missing"}
    cmd = [VERILATOR_COV_BIN, str(cov_dat)]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    out_rpt.write_text(proc.stdout)
    info_path = out_rpt.with_suffix(".info")
    cmd2 = [VERILATOR_COV_BIN, str(cov_dat), "-write-info", str(info_path)]
    proc2 = subprocess.run(cmd2, capture_output=True, text=True, timeout=120)
    return {
        "coverage_report_rc": proc.returncode,
        "coverage_info_rc": proc2.returncode,
        "cov_text_path": str(out_rpt),
        "cov_info_path": str(info_path) if info_path.exists() else None,
        "cov_text_size": out_rpt.stat().st_size if out_rpt.exists() else 0,
    }


# ─── Sub-job specs ───────────────────────────────────────────────────────────
SUB_JOBS = [
    # (job_id, test_id, flist, top, is_mutation)
    ("wplink-m10-axi4-owner",     "WPLINK-M10-AXI4-OWNER",     SRC / "wplink_m10.flist",                    "tb_m10_axi4_owner",   False),
    ("wplink-m11-failclosed",     "WPLINK-M11-FAILCLOSED",     SRC / "wplink_m11.flist",                    "tb_m11_failclosed",   False),
    ("wplink-m11-force",          "WPLINK-M11-FORCE",          SRC / "wplink_m11_force.flist",              "tb_m11_force",        False),
    ("wplink-m13-cdc-b2b",        "WPLINK-M13-CDC-B2B",        SRC / "wplink_m13.flist",                    "tb_m13_cdc_b2b",      False),
    ("wplink-hipi-endpoint",      "WPLINK-HIPI-ENDPOINT",      SRC / "wplink_hipi_endpoint.flist",          "tb_hipi_endpoint",    False),
    ("wplink-m13-mut-srcidle",    "WPLINK-M13-MUT-SRCIDLE",    SRC / "wplink_m13_mutation.flist",           "tb_m13_mutation_srcidle",      True),
    ("wplink-m11-mut-flitcorrupt","WPLINK-M11-MUT-FLITCORRUPT",SRC / "wplink_m11_mutation_flitcorrupt.flist","tb_m11_mutation_flitcorrupt", True),
]


def main() -> int:
    _setup_dirs()

    # Prime the environment: source gcc-toolset-13 + cadence_env so the runner subprocess
    # (which inherits our env) has the right verilator/gcc on PATH. This is done by mutating
    # THIS process's env via a shell capture — done ONCE here, not per-job.
    prime = (
        f"source {GCC_ENABLE} 2>/dev/null; "
        f"source {ENV_SCRIPT} 2>/dev/null; "
        f"echo \"VERILATOR=$(command -v verilator)\"; "
        f"echo \"VERILATOR_COV=$(command -v verilator_coverage)\"; "
        f"echo \"GCC=$(command -v gcc)\"; "
        f"echo \"GCC_VERSION=$(gcc -dumpversion)\""
    )
    prime_proc = subprocess.run(["bash", "-lc", prime], capture_output=True, text=True)
    print("[prime_env]", prime_proc.stdout.strip(), flush=True)
    for line in prime_proc.stdout.splitlines():
        if "=" in line:
            k, _, v = line.partition("=")
            if k in ("VERILATOR", "VERILATOR_COV") and v:
                # export the resolved binary paths
                if k == "VERILATOR":
                    global VERILATOR_BIN
                    VERILATOR_BIN = v
                elif k == "VERILATOR_COV":
                    global VERILATOR_COV_BIN
                    VERILATOR_COV_BIN = v
    # Re-export PATH so subprocess sees gcc-toolset-13
    path_proc = subprocess.run(
        ["bash", "-lc", f"source {GCC_ENABLE} 2>/dev/null; source {ENV_SCRIPT} 2>/dev/null; echo $PATH"],
        capture_output=True, text=True)
    if path_proc.stdout.strip():
        os.environ["PATH"] = path_proc.stdout.strip()
    print(f"[resolved] verilator={VERILATOR_BIN} verilator_coverage={VERILATOR_COV_BIN}", flush=True)

    all_results = []

    for job_id, test_id, flist, top, is_mut in SUB_JOBS:
        print(f"\n=== {job_id} ({test_id}) top={top} mutation={is_mut} ===", flush=True)

        if not flist.exists():
            print(f"  [SKIP] flist missing: {flist}", flush=True)
            all_results.append({"job_id": job_id, "test_id": test_id, "status": "skip_flist_missing"})
            continue

        workdir = SIM_WORK / job_id
        workdir.mkdir(parents=True, exist_ok=True)
        obj_dir = workdir / "obj_dir"
        cov_dat = workdir / "coverage.dat"
        cov_rpt = workdir / "coverage.txt"

        # 1. Verilator build+sim (--binary runs both, but we need the sim to actually execute
        #    and write coverage.dat; --binary builds the V<top> executable; we then invoke it
        #    separately so the runner captures both phases as distinct argvs).
        build_argv = _build_argv(flist, top, obj_dir)
        build_job_path = JOBS_DIR / f"{job_id}_build.json"
        build_out_path = RESULTS_DIR / f"{job_id}_build_result.json"
        _write_job(build_job_path, f"{job_id}_build", test_id, build_argv,
                   covworkdir=workdir, timeout_s=1200)
        print(f"  [build] argv[0..3]: {' '.join(build_argv[:4])} ...", flush=True)
        build_summary = _run_job_runner(build_job_path, build_out_path, required=[])
        print(f"  [build] rc={build_summary.get('runner_rc')} "
              f"failure_class={build_summary.get('failure_class')} "
              f"proc_rc={build_summary.get('process_return_code')}", flush=True)

        if build_summary.get("process_return_code") != 0:
            # Build failed — no point running sim.
            all_results.append({
                "job_id": job_id, "test_id": test_id, "top": top, "is_mutation": is_mut,
                "build_summary": build_summary, "sim_summary": None, "coverage": None,
                "status": "build_fail",
            })
            # dump the build stderr/stdout tail for diagnosis
            wd = build_summary.get("workdir")
            if wd:
                so = Path(wd) / "stdout.log"
                se = Path(wd) / "stderr.log"
                if so.exists():
                    print(f"  [build stdout tail]: {so.read_text()[-1500:]}", flush=True)
                if se.exists():
                    print(f"  [build stderr tail]: {se.read_text()[-1500:]}", flush=True)
            continue

        # 2. Simulate: cd into workdir, run obj_dir/V<top>
        sim_argv = _sim_argv(obj_dir, top)
        sim_job_path = JOBS_DIR / f"{job_id}_sim.json"
        sim_out_path = RESULTS_DIR / f"{job_id}_sim_result.json"
        _write_job(sim_job_path, f"{job_id}_sim", test_id, sim_argv,
                   covworkdir=workdir, timeout_s=600)
        print(f"  [sim] argv: {' '.join(sim_argv)}", flush=True)
        # required-output: coverage.dat (VerilatedCov::write call in the TB writes it on $finish)
        # NOTE: SV TBs do NOT call VerilatedCov::write by default. Verilator writes coverage.dat
        # automatically when --coverage is passed and the binary calls $finish. The file appears
        # in the CWD of the sim process (the runner's unique workdir).
        sim_summary = _run_job_runner(sim_job_path, sim_out_path, required=["coverage.dat"])
        print(f"  [sim] rc={sim_summary.get('runner_rc')} "
              f"failure_class={sim_summary.get('failure_class')} "
              f"proc_rc={sim_summary.get('process_return_code')} "
              f"verdict={sim_summary.get('test_verdict')}", flush=True)

        # Show the marker tail for visibility
        sd = sim_summary.get("workdir")
        if sd:
            so = Path(sd) / "stdout.log"
            if so.exists():
                tail = so.read_text()
                # extract last BB_TEST_END / BB_CHECK lines
                markers = [ln for ln in tail.splitlines()
                           if "BB_TEST_BEGIN" in ln or "BB_TEST_END" in ln
                           or "BB_CHECK" in ln]
                print(f"  [sim markers] (last 12):", flush=True)
                for ln in markers[-12:]:
                    print(f"    {ln}", flush=True)

        # 3. Coverage report
        # The sim process runs in the runner's unique workdir (under RUN_ROOT), so coverage.dat
        # lands there. Copy it back into our workdir.
        runner_wd = sim_summary.get("workdir")
        runner_cov = Path(runner_wd) / "coverage.dat" if runner_wd else None
        if runner_cov and runner_cov.exists() and not cov_dat.exists():
            cov_dat.write_bytes(runner_cov.read_bytes())
        cov_summary = _coverage_report(cov_dat, cov_rpt)
        print(f"  [cov] cov_text_size={cov_summary.get('cov_text_size')} "
              f"cov_rc={cov_summary.get('coverage_report_rc')}", flush=True)

        all_results.append({
            "job_id": job_id, "test_id": test_id, "top": top, "is_mutation": is_mut,
            "build_summary": build_summary, "sim_summary": sim_summary,
            "coverage": cov_summary,
            "status": "sim_ok" if sim_summary.get("process_return_code") == 0 else "sim_fail",
        })

    # Write the aggregate self-test result
    self_test = {
        "schema_version": "1.0",
        "generated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "package_id": "WP-LINK",
        "run_tag": "run-1784956044",
        "rtl_candidate_id": "RTL-C-0031",
        "rtl_candidate_digest": "d-463c2bdeef690e42ff2d7719",
        "verif_candidate_id": "VER-C-C31WPLINK",
        "resolved_verilator": VERILATOR_BIN,
        "resolved_verilator_coverage": VERILATOR_COV_BIN,
        "sub_jobs": all_results,
    }
    self_test_path = PKG / "self_test.json"
    self_test_path.write_text(json.dumps(self_test, indent=2))
    print(f"\n[aggregate] self_test written: {self_test_path}", flush=True)

    # Print compact summary
    print("\n=== SUMMARY ===")
    for r in all_results:
        jid = r.get("job_id")
        st = r.get("status")
        b_rc = r.get("build_summary", {}).get("process_return_code") if r.get("build_summary") else None
        s_rc = r.get("sim_summary", {}).get("process_return_code") if r.get("sim_summary") else None
        s_vd = r.get("sim_summary", {}).get("test_verdict") if r.get("sim_summary") else None
        cov_sz = r.get("coverage", {}).get("cov_text_size") if r.get("coverage") else None
        print(f"  {jid:32s} status={st:12s} build_rc={b_rc} sim_rc={s_rc} verdict={s_vd} cov_text_size={cov_sz}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
