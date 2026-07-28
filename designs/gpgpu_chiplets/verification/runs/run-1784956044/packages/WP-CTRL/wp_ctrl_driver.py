#!/usr/bin/env python3
"""WP-CTRL package build/sim/coverage driver (run-1784956044).

Drives the rtl_job_runner.py for each sub-job, parses BB_TEST_BEGIN/CHECK/END
markers, collects coverage.dat metrics, and runs the two negative-mutation
sweeps (WP_MUT_DEFAULT_DENY_FLIP, WP_MUT_APERTURE_FORCE_OPEN).

Authoritative evidence is the markers + coverage.dat; this script does NOT
decide coverage closure (NO_SELF_CLOSURE).
"""
from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

PKG = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-CTRL")
SRC = PKG / "src"
WORK = PKG / "work"
SIM_WORK = PKG / "sim_work"
BUILD = PKG / "build"
LOGS = PKG / "logs"
RUNNER = Path("/home/s8/Babel/.claude/scripts/rtl_job_runner.py")
PY = Path("/home/s8/Babel/.venv/bin/python")
VERILATOR = Path("/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator")
GCC13_ENABLE = "/opt/rh/gcc-toolset-13/enable"

for d in (WORK, SIM_WORK, BUILD, LOGS):
    d.mkdir(parents=True, exist_ok=True)

CAND = "RTL-C-0031"
RUN_TAG = "run-1784956044"
CAND_DIGEST = "d-463c2bdeef690e42ff2d7719"

# Verilator warning suppressions (carried forward from prior round + extras)
VERILATOR_WFLAGS = [
    "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-BLKANDNBLK", "-Wno-CASEINCOMPLETE",
    "-Wno-UNDRIVEN", "-Wno-WIDTHCONCAT", "-Wno-PINMISSING", "-Wno-IMPLICIT",
    "-Wno-LITENDIAN", "-Wno-UNUSED", "-Wno-PINCONNECTEMPTY", "-Wno-DECLFILENAME",
    "-Wno-TIMESCALEMOD", "-Wno-fatal",
]


@dataclass
class SubJobResult:
    job_id: str
    flist: str
    top: str
    defines: list[str]
    compile_rc: int = -1
    sim_rc: int = -1
    pass_checks: int = 0
    fail_checks: int = 0
    test_count: int = 0
    aggregate_verdict: str = "unknown"
    aggregate_errors: int = -1
    markers: list[str] = field(default_factory=list)
    coverage_dat: str | None = None
    coverage_lines_hit: int | None = None
    coverage_lines_total: int | None = None
    coverage_toggles_hit: int | None = None
    coverage_toggles_total: int | None = None
    coverage_branches_hit: int | None = None
    coverage_branches_total: int | None = None
    coverage_exprs_hit: int | None = None
    coverage_exprs_total: int | None = None
    error: str | None = None


def _runner(job_id: str, command: list[str], cwd: Path, log_dir: Path,
            timeout_s: int = 1800, env_extra: dict[str, str] | None = None) -> dict[str, Any]:
    cfg: dict[str, Any] = {
        "job_id": job_id,
        "command": command,
        "shell": False,
        "cwd": str(cwd),
        "timeout_s": timeout_s,
        "env": env_extra or {},
        "declared_typed_status": "unknown",
        "log_dir": str(log_dir),
        "expect_rc": 0,
    }
    cfg_path = log_dir / f"{job_id}.runner.json"
    cfg_path.write_text(json.dumps(cfg, indent=2))
    res = subprocess.run(
        [str(PY), str(RUNNER), "run", "--config", str(cfg_path)],
        capture_output=True, text=True, timeout=timeout_s + 60,
    )
    # The runner writes a normalized result JSON to:
    #   <log_dir>/job_logs/<job_id>.result.json
    # AND prints it (multi-line pretty) to stdout. Prefer the file (atomic).
    result_file = log_dir / "job_logs" / f"{job_id}.result.json"
    if result_file.exists():
        try:
            return json.loads(result_file.read_text())
        except Exception:
            pass
    # Fallback: parse stdout as multi-line JSON
    out = res.stdout.strip()
    try:
        return json.loads(out)
    except Exception:
        return {"runner_status": "runner_unknown",
                "rc": res.returncode,
                "stdout": out[:2000], "stderr": res.stderr[:2000],
                "error": f"runner rc={res.returncode}; no result file at {result_file}"}


def _parse_markers(sim_log: Path) -> tuple[list[str], int, int, int, str, int]:
    """Return (markers, pass, fail, test_count, agg_verdict, agg_errors)."""
    if not sim_log.exists():
        return [], 0, 0, 0, "no_log", -1
    text = sim_log.read_text(errors="replace")
    markers = re.findall(r"^BB_(?:TEST_BEGIN|CHECK|TEST_END|WARN).*$", text, re.MULTILINE)
    pass_n = len(re.findall(r"BB_CHECK name=\S+ status=PASS", text))
    fail_n = len(re.findall(r"BB_CHECK name=\S+ status=FAIL", text))
    test_n = len(re.findall(r"BB_TEST_BEGIN test_id=", text))
    # exclude WATCHDOG pseudo-test from the directed count if it fired
    watchdog = bool(re.search(r"BB_TEST_BEGIN test_id=\S*-WATCHDOG\b", text))
    if watchdog:
        test_n -= 1
    m = re.search(r"BB_TEST_BEGIN test_id=\S*-AGGREGATE\b", text)
    agg_verdict = "no_aggregate"
    agg_err = -1
    if m:
        # find the next BB_TEST_END after aggregate
        tail = text[m.start():]
        em = re.search(r"BB_TEST_END verdict=(\S+) errors=(\d+)", tail)
        if em:
            agg_verdict = em.group(1)
            agg_err = int(em.group(2))
    return markers, pass_n, fail_n, test_n, agg_verdict, agg_err


def _parse_coverage(cov_dat: Path) -> dict[str, int | None]:
    """Extract line/toggle/branch/expr hit+total from a Verilator coverage.dat.

    HV-WPCTRL-DRIVER-01: the previous regex parsed a non-existent 'l'/'t'
    section format, always returning 0/0. Verilator emits one C-record per
    coverage point; the canonical aggregator is the verilator_coverage binary
    (--report summary), which yields authoritative hit/total numbers.
    """
    out: dict[str, int | None] = {
        "lines_hit": None, "lines_total": None,
        "toggles_hit": None, "toggles_total": None,
        "branches_hit": None, "branches_total": None,
        "exprs_hit": None, "exprs_total": None,
    }
    if not cov_dat.exists():
        return out
    vcov = shutil.which("verilator_coverage")
    if not vcov:
        # fall back to the pinned native install path
        vcov = "/home/s8/.local/bin/verilator_coverage"
    if not Path(vcov).exists():
        return out
    try:
        proc = subprocess.run(
            [vcov, "--report", "summary", str(cov_dat)],
            capture_output=True, text=True, timeout=60,
        )
        text = proc.stdout
    except Exception:
        return out
    patterns = {
        "lines":    r"line\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)",
        "toggles":  r"toggle\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)",
        "branches": r"branch\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)",
        "exprs":    r"expr\s*:\s*([\d.]+)%\s*\(\s*(\d+)/\s*(\d+)\)",
    }
    hits = {}
    for key, pat in patterns.items():
        m = re.search(pat, text)
        if m:
            hits[key] = (int(m.group(2)), int(m.group(3)))
    if "lines" in hits:
        out["lines_hit"], out["lines_total"] = hits["lines"]
    if "toggles" in hits:
        out["toggles_hit"], out["toggles_total"] = hits["toggles"]
    if "branches" in hits:
        out["branches_hit"], out["branches_total"] = hits["branches"]
    if "exprs" in hits:
        out["exprs_hit"], out["exprs_total"] = hits["exprs"]
    return out


def _gcc13_env() -> dict[str, str]:
    """Build an env_extra dict that puts gcc-toolset-13 first.

    Required for Verilator --timing: the C++ backend needs -fcoroutines, which
    system g++ 8.5 rejects. rtl_job_runner merges this over os.environ.
    """
    if not Path(GCC13_ENABLE).exists():
        return {}
    out = subprocess.run(
        ["bash", "-c", f"source {GCC13_ENABLE} >/dev/null 2>&1 && env"],
        capture_output=True, text=True,
    )
    wanted = ("PATH", "LD_LIBRARY_PATH", "PCP_DIR", "PKG_CONFIG_PATH",
              "INFOPATH", "MANPATH", "CXX", "CPLUS_INCLUDE_PATH")
    env: dict[str, str] = {}
    for ln in out.stdout.splitlines():
        if "=" not in ln:
            continue
        k, v = ln.split("=", 1)
        if k in wanted:
            env[k] = v
    # Verilator honors CXX for the link step.
    env["CXX"] = "/opt/rh/gcc-toolset-13/root/usr/bin/g++"
    return env


def build_and_sim(sub_job: SubJobResult, mutation_tag: str = "golden") -> SubJobResult:
    """Build with Verilator --binary --timing --coverage, then run the sim."""
    obj_dir = BUILD / f"obj_{sub_job.job_id}_{mutation_tag}"
    obj_dir.mkdir(parents=True, exist_ok=True)
    binary = obj_dir / f"V{sub_job.top}"
    # Render the flist to an absolute file list
    flist_path = SRC / sub_job.flist
    files: list[str] = []
    for ln in flist_path.read_text().splitlines():
        s = ln.strip()
        if not s or s.startswith("//"):
            continue
        files.append(s)
    # 1) Verilator compile
    compile_cmd = [
        str(VERILATOR), "--binary", "--timing", "--assert", "--coverage",
        "-CFLAGS", "-fcoroutines",
        "--cc", "--exe", "-Mdir", str(obj_dir),
        "-top", sub_job.top,
    ] + VERILATOR_WFLAGS
    for df in sub_job.defines:
        compile_cmd.append(f"+define+{df}")
    compile_cmd += ["+define+BB_SIM_MODE=1", "+define+SYNTHESIS"]
    compile_cmd += files
    env_extra = _gcc13_env()
    # gcc-toolset-13 must be on PATH for Verilator --timing (coroutines)
    # HV-WPCTRL-DRIVER-01: previously env_extra was {} so the runner fell back
    # to system gcc 8.5 which rejects -fcoroutines, breaking 5/7 sub-jobs at link.
    rc = _runner(f"{sub_job.job_id}_{mutation_tag}_compile", compile_cmd,
                 cwd=PKG, log_dir=LOGS, timeout_s=1800, env_extra=env_extra)
    sub_job.compile_rc = rc.get("rc", -1) if isinstance(rc, dict) else -1
    if sub_job.compile_rc != 0:
        sub_job.error = f"compile failed: rc={sub_job.compile_rc}; runner_status={rc.get('runner_status')}"
        # capture last bit of stderr for diagnostics
        se = rc.get("stderr_log") or rc.get("stderr") or ""
        if se and Path(se).exists():
            sub_job.error += " (see " + str(se) + ")"
        return sub_job
    # 2) Run the sim binary
    if not binary.exists():
        # Verilator names it V<top> in obj_dir
        sub_job.error = f"binary not found: {binary}"
        sub_job.sim_rc = -1
        return sub_job
    sim_log = SIM_WORK / f"{sub_job.job_id}_{mutation_tag}.sim.log"
    sim_cmd = [str(binary)]
    # HV-WPCTRL-DRIVER-01: Verilator --coverage writes coverage.dat into the
    # sim CWD, so each sub-job needs its own CWD or later sims overwrite the
    # file. Use a per-(job,mutation) subdir.
    sim_cwd = SIM_WORK / f"{sub_job.job_id}_{mutation_tag}"
    sim_cwd.mkdir(parents=True, exist_ok=True)
    rc = _runner(f"{sub_job.job_id}_{mutation_tag}_sim", sim_cmd,
                 cwd=sim_cwd, log_dir=LOGS, timeout_s=600)
    sub_job.sim_rc = rc.get("rc", -1) if isinstance(rc, dict) else -1
    # HV-WPCTRL-DRIVER-01: runner writes stdout under logs/job_logs/, not logs/.
    # Previously this looked at LOGS/<job_id>_sim.stdout.log (wrong dir), so the
    # sim_log was never populated and markers reported 0/0/0/no_log even though
    # the sim actually emitted BB_TEST_BEGIN/CHECK/END. Prefer the runner's
    # stdout_log field (authoritative), fall back to a direct path probe.
    stdout_path: Path | None = None
    if isinstance(rc, dict) and rc.get("stdout_log"):
        stdout_path = Path(rc["stdout_log"])
    if stdout_path is None or not stdout_path.exists():
        for cand in (
            LOGS / "job_logs" / f"{sub_job.job_id}_{mutation_tag}_sim.stdout.log",
            LOGS / f"{sub_job.job_id}_{mutation_tag}_sim.stdout.log",
        ):
            if cand.exists():
                stdout_path = cand
                break
    if stdout_path is not None and stdout_path.exists():
        sim_log.write_text(stdout_path.read_text(errors="replace"))
    markers, p, f_, t, v, e = _parse_markers(sim_log)
    sub_job.markers = markers
    sub_job.pass_checks = p
    sub_job.fail_checks = f_
    sub_job.test_count = t
    sub_job.aggregate_verdict = v
    sub_job.aggregate_errors = e
    # 3) Coverage — Verilator writes coverage.dat into the sim CWD.
    cov_dat = sim_cwd / "coverage.dat"
    if cov_dat.exists():
        # copy to sim_work with sub-job tag for the regression to pick up
        dst = SIM_WORK / f"coverage_{sub_job.job_id}_{mutation_tag}.dat"
        dst.write_text(cov_dat.read_text(errors="replace"))
        sub_job.coverage_dat = str(dst)
        cm = _parse_coverage(dst)
        sub_job.coverage_lines_hit = cm["lines_hit"]
        sub_job.coverage_lines_total = cm["lines_total"]
        sub_job.coverage_toggles_hit = cm["toggles_hit"]
        sub_job.coverage_toggles_total = cm["toggles_total"]
        sub_job.coverage_branches_hit = cm["branches_hit"]
        sub_job.coverage_branches_total = cm["branches_total"]
        sub_job.coverage_exprs_hit = cm["exprs_hit"]
        sub_job.coverage_exprs_total = cm["exprs_total"]
    return sub_job


# Sub-job definitions
SUB_JOBS = [
    SubJobResult(job_id="tb_top", flist="file_list_tb_top.f",
                 top="wp_ctrl_tb_top", defines=[]),
    SubJobResult(job_id="srcid", flist="file_list_srcid.f",
                 top="wp_ctrl_srcid_tb", defines=[]),
    SubJobResult(job_id="csr", flist="file_list_csr.f",
                 top="tb_system_csr", defines=[]),
    SubJobResult(job_id="sec", flist="file_list_sec.f",
                 top="tb_security_policy", defines=[]),
    SubJobResult(job_id="tap", flist="file_list_tap.f",
                 top="tb_jtag_tap", defines=[]),
    SubJobResult(job_id="dft", flist="file_list_dft.f",
                 top="tb_dft_lifecycle", defines=[]),
    SubJobResult(job_id="fifo", flist="file_list_fifo.f",
                 top="tb_cbb_fifo", defines=[]),
]

# Mutation variants (only on the tb_top job — MUT-01/MUT-02 live there)
MUTATIONS = [
    ("default_deny_flip", "tb_top", ["WP_MUT_DEFAULT_DENY_FLIP"]),
    ("aperture_force_open", "tb_top", ["WP_MUT_APERTURE_FORCE_OPEN"]),
]


def main() -> int:
    print(f"[wp_ctrl_driver] PKG={PKG}")
    print(f"[wp_ctrl_driver] candidate={CAND}@{CAND_DIGEST} run_tag={RUN_TAG}")
    results: dict[str, Any] = {
        "package_id": "WP-CTRL",
        "verif_candidate_id": CAND,
        "candidate_digest": CAND_DIGEST,
        "run_tag": RUN_TAG,
        "backend": "verilator-5.050 (--timing, --coverage)",
        "sub_jobs": {},
        "mutations": {},
    }
    # Source GCC 13 into the environment for Verilator --timing
    gcc_env_path = Path(GCC13_ENABLE)
    if gcc_env_path.exists():
        # Probe gcc version with toolset-13 sourced
        probe = subprocess.run(
            ["bash", "-c", f"source {GCC13_ENABLE} && which gcc && gcc --version"],
            capture_output=True, text=True,
        )
        print(f"[wp_ctrl_driver] gcc13 probe: {probe.stdout.strip().splitlines()[-1] if probe.stdout else 'no-output'}")

    # ---- Golden sub-jobs ----
    for sj in SUB_JOBS:
        print(f"[wp_ctrl_driver] === golden {sj.job_id} (top={sj.top}) ===")
        build_and_sim(sj, "golden")
        d = {
            "compile_rc": sj.compile_rc,
            "sim_rc": sj.sim_rc,
            "pass_checks": sj.pass_checks,
            "fail_checks": sj.fail_checks,
            "test_count": sj.test_count,
            "aggregate_verdict": sj.aggregate_verdict,
            "aggregate_errors": sj.aggregate_errors,
            "coverage_dat": sj.coverage_dat,
            "coverage_lines_hit": sj.coverage_lines_hit,
            "coverage_lines_total": sj.coverage_lines_total,
            "coverage_toggles_hit": sj.coverage_toggles_hit,
            "coverage_toggles_total": sj.coverage_toggles_total,
            "coverage_branches_hit": sj.coverage_branches_hit,
            "coverage_branches_total": sj.coverage_branches_total,
            "coverage_exprs_hit": sj.coverage_exprs_hit,
            "coverage_exprs_total": sj.coverage_exprs_total,
            "error": sj.error,
            "markers_head": sj.markers[:6],
        }
        results["sub_jobs"][sj.job_id] = d
        print(f"  compile_rc={sj.compile_rc} sim_rc={sj.sim_rc} "
              f"pass={sj.pass_checks} fail={sj.fail_checks} tests={sj.test_count} "
              f"agg={sj.aggregate_verdict}/{sj.aggregate_errors}")
        if sj.error:
            print(f"  ERROR: {sj.error}")

    # ---- Mutation sweeps (tb_top only) ----
    for mut_tag, job_id, defines in MUTATIONS:
        print(f"[wp_ctrl_driver] === mutation {mut_tag} (job={job_id}, defines={defines}) ===")
        # find base sub-job and clone
        base = next(s for s in SUB_JOBS if s.job_id == job_id)
        mut_sj = SubJobResult(
            job_id=f"{job_id}_{mut_tag}",
            flist=base.flist, top=base.top, defines=defines,
        )
        build_and_sim(mut_sj, mut_tag)
        # Mutation is "caught" if MUT-01/MUT-02 emitted PASS for the *_caught check
        caught = False
        caught_marker = ""
        for m in mut_sj.markers:
            if ("mut_default_deny_flip_caught" in m or
                "mut_aperture_force_open_caught" in m) and "status=PASS" in m:
                caught = True
                caught_marker = m
                break
        # Also: under mutation the *golden* check should FAIL (the other branch)
        golden_failed = False
        for m in mut_sj.markers:
            if ("mut_default_deny_polarity_golden" in m or
                "mut_aperture_gate_golden" in m) and "status=FAIL" in m:
                golden_failed = True
                break
        results["mutations"][mut_tag] = {
            "compile_rc": mut_sj.compile_rc,
            "sim_rc": mut_sj.sim_rc,
            "pass_checks": mut_sj.pass_checks,
            "fail_checks": mut_sj.fail_checks,
            "aggregate_verdict": mut_sj.aggregate_verdict,
            "aggregate_errors": mut_sj.aggregate_errors,
            "mutation_caught_pass": caught,
            "mutation_caught_marker": caught_marker,
            "golden_invariant_failed_under_mutation": golden_failed,
            "coverage_dat": mut_sj.coverage_dat,
            "markers_tail": mut_sj.markers[-10:],
        }
        print(f"  compile_rc={mut_sj.compile_rc} sim_rc={mut_sj.sim_rc} "
              f"pass={mut_sj.pass_checks} fail={mut_sj.fail_checks} "
              f"caught={caught} golden_failed={golden_failed}")

    # ---- Aggregate coverage across golden sub-jobs ----
    def _agg(key_h: str, key_t: str) -> tuple[int, int]:
        h = sum((r.get(key_h) or 0) for r in results["sub_jobs"].values())
        t = sum((r.get(key_t) or 0) for r in results["sub_jobs"].values())
        return h, t
    tot_lh, tot_lt = _agg("coverage_lines_hit", "coverage_lines_total")
    tot_th, tot_tt = _agg("coverage_toggles_hit", "coverage_toggles_total")
    tot_bh, tot_bt = _agg("coverage_branches_hit", "coverage_branches_total")
    tot_eh, tot_et = _agg("coverage_exprs_hit", "coverage_exprs_total")
    results["coverage_aggregate"] = {
        "lines_hit": tot_lh, "lines_total": tot_lt,
        "lines_pct": round(100.0 * tot_lh / tot_lt, 2) if tot_lt else None,
        "toggles_hit": tot_th, "toggles_total": tot_tt,
        "toggles_pct": round(100.0 * tot_th / tot_tt, 2) if tot_tt else None,
        "branches_hit": tot_bh, "branches_total": tot_bt,
        "branches_pct": round(100.0 * tot_bh / tot_bt, 2) if tot_bt else None,
        "exprs_hit": tot_eh, "exprs_total": tot_et,
        "exprs_pct": round(100.0 * tot_eh / tot_et, 2) if tot_et else None,
    }
    print(f"[wp_ctrl_driver] coverage_aggregate: lines={tot_lh}/{tot_lt} "
          f"toggles={tot_th}/{tot_tt} branches={tot_bh}/{tot_bt} exprs={tot_eh}/{tot_et}")

    # ---- Overall status ----
    all_compile = all(r["compile_rc"] == 0 for r in results["sub_jobs"].values())
    all_sim = all(r["sim_rc"] == 0 for r in results["sub_jobs"].values())
    any_fail = any(r["fail_checks"] > 0 for r in results["sub_jobs"].values())
    all_mut_caught = all(m["mutation_caught_pass"] for m in results["mutations"].values())
    if all_compile and all_sim and not any_fail and all_mut_caught:
        overall = "pass"
    elif not all_compile:
        overall = "tool_error"
    elif any_fail:
        overall = "failed"
    else:
        overall = "partial"
    results["overall_status"] = overall
    print(f"[wp_ctrl_driver] OVERALL STATUS: {overall}")

    out_path = PKG / "driver_result.json"
    out_path.write_text(json.dumps(results, indent=2))
    print(f"[wp_ctrl_driver] wrote {out_path}")
    return 0 if overall in ("pass", "partial") else 1


if __name__ == "__main__":
    sys.exit(main())
