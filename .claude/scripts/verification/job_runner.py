#!/home/s8/Babel/.venv/bin/python
"""job_runner.py — the general controlled dynamic-job executor (refactor plan §15.1/§14.3/§14.4).

FALSE-GREEN PREVENTED (§4.5/§5.4): the old rendered shell saved `rc_sim` but ended on a bare
`echo`, so the shell exited 0 even after a segfault; the parser then read a mixed log and
called it valid. This runner NEVER lets a tool marker override a process fact. It:

  * executes an argv ARRAY via subprocess (no shell string, no interpolation, §15.1);
  * captures the REAL returncode, terminating signal, and timeout as first-class facts;
  * gives every job a UNIQUE workdir/xmlibdirname/covworkdir/covtest (§14.3) so parallel
    jobs never share a coverage DB or lib dir;
  * writes command.json (the exact argv + digest) and a human replay .sh (set -o pipefail +
    explicit `exit "$rc"`) — but the canonical result comes from the Python process API, the
    replay script is diagnostics only;
  * verifies required outputs exist, are non-empty, are FRESH (mtime after start), and digests
    them;
  * emits a verification_job_result.json where PROCESS facts (rc/signal/compile/elab/sim) are
    SEPARATE from the parsed test_verdict; unknown/tool_error/not_run are first-class and are
    NEVER coerced to pass;
  * classifies the failure per the §14.4 retry table (retryable vs terminal).

The parser (parse_xcelium/parse_verilator) is invoked/consumed downstream; this runner decides
the process-level compile/elaboration/simulation status and defers the semantic verdict to the
typed verdict passed in or parsed — it never infers pass from a missing field.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shlex
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

# §14.4 retry policy table → failure class → auto-retry?
RETRY_TABLE = {
    "license_unavailable": {"auto_retry": True, "handling": "exponential backoff + semaphore"},
    "host_interruption": {"auto_retry": True, "handling": "new attempt, preserve old evidence"},
    "compile_error": {"auto_retry": False, "handling": "return to test author / RTL owner"},
    "elaboration_error": {"auto_retry": False, "handling": "return to test author / RTL owner"},
    "assertion_failure": {"auto_retry": False, "handling": "technical triage"},
    "timeout": {"auto_retry": False, "handling": "preserve wave/seed, classify"},
    "parser_schema_error": {"auto_retry": False, "handling": "infrastructure bug, block release"},
    "crash": {"auto_retry": False, "handling": "technical triage"},
    "none": {"auto_retry": False, "handling": "no failure"},
}


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _sha256_file(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _unique_workdir(root: Path, job_id: str) -> Path:
    """A unique run dir per job (§14.3) — never shared across parallel jobs. Includes pid+ns
    so a re-run of the same job_id also gets a fresh dir (no stale coverage DB reuse)."""
    stamp = time.strftime("%Y%m%d_%H%M%S")
    uniq = f"{job_id}_{stamp}_{os.getpid()}_{time.time_ns() % 1_000_000}"
    wd = root / uniq
    wd.mkdir(parents=True, exist_ok=False)
    return wd


def _classify_failure(rc: int, sig: int | None, timed_out: bool, stderr: str, stdout: str) -> str:
    """Map process facts → typed failure class (§14.4). Process facts win over any log marker."""
    if timed_out:
        return "timeout"
    if sig is not None:
        return "crash"  # killed by a signal (e.g. SIGSEGV) — never a pass
    blob = f"{stderr}\n{stdout}"
    low = blob.lower()
    if ("license" in low and ("denied" in low or "checkout" in low
                              or "no such feature" in low or "unavailable" in low)):
        return "license_unavailable"
    if rc == 0:
        return "none"
    if "elaborat" in low and "error" in low:
        return "elaboration_error"
    if any(k in low for k in ("compile error", "*e,", "syntax error", "cannot find")):
        return "compile_error"
    if "assertion" in low and ("fail" in low or "error" in low):
        return "assertion_failure"
    return "crash"


def _process_statuses(rc: int, failure_class: str) -> tuple[str, str, str]:
    """Derive (compile, elaboration, simulation) status from process facts. Conservative:
    a failure before a phase leaves later phases not_run; a clean rc==0 marks all pass at the
    PROCESS level (semantic verdict is decided separately by the parser)."""
    if failure_class == "compile_error":
        return "fail", "not_run", "not_run"
    if failure_class == "elaboration_error":
        return "pass", "fail", "not_run"
    if failure_class in ("license_unavailable", "host_interruption"):
        return "not_run", "not_run", "not_run"
    if failure_class in ("crash", "timeout", "assertion_failure"):
        # got far enough to start simulating, then died/failed
        return "pass", "pass", "fail"
    if rc == 0 and failure_class == "none":
        return "pass", "pass", "pass"
    return "pass", "pass", "fail"


def run_job(job: dict, run_root: Path, required_outputs: list[str] | None,
            env_allowlist: list[str] | None) -> dict:
    """Execute one verification_job and return a verification_job_result dict."""
    job_id = job["job_id"]
    test_id = job["test_id"]
    backend = job["backend"]
    command = list(job["command"])
    timeout_s = job.get("timeout_s")
    candidate_id = job.get("candidate_id")

    if not command:
        raise ValueError("job.command must be a non-empty argv array")

    workdir = _unique_workdir(run_root, job_id)
    command_digest = _sha256_bytes(json.dumps(command, sort_keys=True).encode())

    # command.json — the exact argv actually executed (dedup/tamper evidence).
    (workdir / "command.json").write_text(json.dumps(
        {"job_id": job_id, "test_id": test_id, "backend": backend,
         "command": command, "command_digest": command_digest,
         "timeout_s": timeout_s, "candidate_id": candidate_id,
         "covworkdir": job.get("covworkdir"), "covtest": job.get("covtest"),
         "xmlibdirname": job.get("xmlibdirname")}, indent=2))

    # Human replay script — pipefail + explicit exit "$rc". Canonical truth is still the
    # Python API below (§15.2.8); this is for a human to reproduce.
    replay = ["#!/usr/bin/env bash", "set -o pipefail", "# replay for job " + job_id,
              "cd " + shlex.quote(str(workdir)),
              " ".join(shlex.quote(c) for c in command),
              'rc=$?', 'echo "exit:$rc"', 'exit "$rc"']
    replay_path = workdir / "replay.sh"
    replay_path.write_text("\n".join(replay) + "\n")
    replay_path.chmod(0o755)

    # Environment: explicit allowlist (§15.1). Sensitive env never copied into report.
    child_env = dict(os.environ)  # inherit; allowlist restricts what we RECORD, not what runs
    recorded_env = {k: child_env[k] for k in (env_allowlist or []) if k in child_env}

    started_at = _now_iso()
    start_mono = time.time()
    timed_out = False
    sig_num: int | None = None
    stdout_txt = ""
    stderr_txt = ""
    try:
        proc = subprocess.run(
            command, cwd=str(workdir), capture_output=True, text=True,
            timeout=timeout_s if timeout_s else None,
        )
        rc = proc.returncode
        stdout_txt = proc.stdout or ""
        stderr_txt = proc.stderr or ""
        if rc < 0:  # terminated by signal
            sig_num = -rc
    except subprocess.TimeoutExpired as e:
        timed_out = True
        rc = 124
        stdout_txt = (e.stdout.decode() if isinstance(e.stdout, bytes) else (e.stdout or "")) if e.stdout else ""
        stderr_txt = (e.stderr.decode() if isinstance(e.stderr, bytes) else (e.stderr or "")) if e.stderr else ""
    except (OSError, ValueError) as e:  # e.g. binary not found → tool_error, not pass
        rc = 127
        stderr_txt = f"RUNNER_EXEC_ERROR: {e}"
    ended_at = _now_iso()

    (workdir / "stdout.log").write_text(stdout_txt)
    (workdir / "stderr.log").write_text(stderr_txt)

    failure_class = _classify_failure(rc, sig_num, timed_out, stderr_txt, stdout_txt)
    compile_status, elab_status, sim_status = _process_statuses(rc, failure_class)

    # Required output freshness (§15.1): each must exist, be non-empty, and be fresh (mtime
    # after job start). A missing/stale required output downgrades the verdict to tool_error.
    missing_outputs: list[str] = []
    output_digests: dict[str, str | None] = {}
    for rel in (required_outputs or []):
        p = (workdir / rel) if not os.path.isabs(rel) else Path(rel)
        if not p.is_file() or p.stat().st_size == 0:
            missing_outputs.append(f"MISSING_OR_EMPTY:{rel}")
        elif p.stat().st_mtime < start_mono - 1:
            missing_outputs.append(f"STALE:{rel}")
        else:
            output_digests[rel] = _sha256_file(p)

    # ── verdict derivation — process facts are AUTHORITATIVE, marker is auxiliary (§15.1) ──
    # test_verdict is NEVER 'pass' unless the process succeeded cleanly AND required outputs
    # are present. A tool marker alone can not lift it. Semantic pass/fail (checker) is left to
    # the parser; here we only refuse to call a broken process a pass.
    if failure_class in ("license_unavailable", "host_interruption"):
        test_verdict = "tool_error"
    elif failure_class in ("compile_error", "elaboration_error"):
        test_verdict = "fail"
    elif failure_class in ("crash", "timeout", "assertion_failure"):
        test_verdict = "fail"
    elif missing_outputs:
        # process exited 0 but the evidence file is missing/stale/empty — not a pass.
        test_verdict = "tool_error"
    elif rc == 0:
        # Clean process + outputs present. The overall verdict stays 'unknown' until a
        # semantic parser confirms a positive checker verdict — exit 0 alone is NOT pass
        # (§15.2.6). Downstream parse_xcelium/parse_verilator promotes unknown→pass only on a
        # structured positive verdict.
        test_verdict = "unknown"
    else:
        test_verdict = "unknown"

    result = {
        "schema_version": "1.0",
        "job_id": job_id,
        "test_id": test_id,
        "seed": job.get("seed"),
        "backend": backend,
        "tool_version": job.get("tool_version"),
        "candidate_id": candidate_id,
        "command_digest": command_digest,
        "started_at": started_at,
        "ended_at": ended_at,
        "timeout_s": timeout_s,
        "process_return_code": rc,
        "signal": sig_num,
        "compile_status": compile_status,
        "elaboration_status": elab_status,
        "simulation_status": sim_status,
        "test_verdict": test_verdict,
        "verdict_markers": {
            "begin_seen": bool(("BB_TEST_BEGIN" in stdout_txt) or ("BB_TEST_BEGIN" in stderr_txt)),
            "end_seen": bool(("BB_TEST_END" in stdout_txt) or ("BB_TEST_END" in stderr_txt)),
            "checker_errors": len([1 for ln in (stdout_txt + stderr_txt).splitlines()
                                   if "BB_CHECK" in ln and "status=fail" in ln]),
        },
        "coverage_db": None,
    }
    covdir = job.get("covworkdir")
    if covdir and Path(covdir).exists():
        result["coverage_db"] = {"path": covdir, "digest": None}

    # Sidecar: full run facts (not part of the strict schema, kept alongside).
    (workdir / "job_facts.json").write_text(json.dumps({
        "failure_class": failure_class,
        "retry": RETRY_TABLE.get(failure_class, RETRY_TABLE["crash"]),
        "timed_out": timed_out,
        "missing_outputs": missing_outputs,
        "output_digests": output_digests,
        "recorded_env": recorded_env,
        "workdir": str(workdir),
        "replay_script": str(replay_path),
    }, indent=2))

    return {"result": result, "workdir": str(workdir),
            "failure_class": failure_class,
            "retry": RETRY_TABLE.get(failure_class, RETRY_TABLE["crash"]),
            "missing_outputs": missing_outputs}


def main() -> int:
    ap = argparse.ArgumentParser(
        description="General controlled dynamic-job executor. Runs a verification_job argv "
                    "array, captures real process facts, emits verification_job_result.json "
                    "(refactor plan §15.1).")
    ap.add_argument("--job", required=True, help="verification_job.json path")
    ap.add_argument("--run-root", required=True, help="root dir under which a unique workdir is created")
    ap.add_argument("--out", required=True, help="verification_job_result.json output path")
    ap.add_argument("--required-output", action="append", default=[],
                    help="path (relative to workdir or absolute) that MUST exist+be fresh; repeatable")
    ap.add_argument("--env-allow", action="append", default=[],
                    help="env var name to RECORD in the sidecar (allowlist); repeatable")
    args = ap.parse_args()

    job_path = Path(args.job)
    if not job_path.is_file():
        print(json.dumps({"valid": False, "error": f"MISSING_JOB:{job_path}"}, indent=2))
        return 1
    try:
        job = json.loads(job_path.read_text())
    except json.JSONDecodeError as e:
        print(json.dumps({"valid": False, "error": f"MALFORMED_JOB:{e}"}, indent=2))
        return 1
    for req in ("job_id", "test_id", "backend", "command"):
        if req not in job:
            print(json.dumps({"valid": False, "error": f"JOB_MISSING_FIELD:{req}"}, indent=2))
            return 1

    out = run_job(job, Path(args.run_root), args.required_output, args.env_allow)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(out["result"], indent=2))

    summary = {
        "valid": True,  # the RUNNER ran; this is not the test verdict
        "job_id": out["result"]["job_id"],
        "process_return_code": out["result"]["process_return_code"],
        "signal": out["result"]["signal"],
        "test_verdict": out["result"]["test_verdict"],
        "failure_class": out["failure_class"],
        "auto_retry": out["retry"]["auto_retry"],
        "missing_outputs": out["missing_outputs"],
        "workdir": out["workdir"],
        "out": args.out,
    }
    print(json.dumps(summary, indent=2))
    # Exit 0 only when the process itself succeeded AND the verdict is not a hard failure.
    # A 'fail'/'tool_error' verdict exits 1 so a shell caller sees the failure; 'unknown'
    # (clean run awaiting semantic parse) also exits 0.
    return 0 if out["result"]["test_verdict"] in ("pass", "unknown") else 1


if __name__ == "__main__":
    sys.exit(main())
