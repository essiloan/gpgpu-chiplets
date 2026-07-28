#!/home/s8/Babel/.venv/bin/python
"""rtl_job_runner.py — the ONLY tool-invocation entry a static RTL worker's Bash may call.

A rendered lint/elaboration job is described by a config JSON (the render step is done
elsewhere; this runner does NOT render and does NOT decide pass/fail). It:
  * runs the configured command under a wall-clock timeout,
  * captures rc / timed_out / terminating signal,
  * writes the raw stdout+stderr logs to disk,
  * writes a normalized result JSON that PASSES THROUGH the job's declared typed_status
    (the runner classifies only execution outcome: tool_error/not_run/timeout; it never
    reinterprets a tool's own pass/fail verdict).

This single-entry design lets the Phase-E bash-validation hook allow exactly one command
(rtl_job_runner.py run --config ...) for a locked-down static worker, instead of an open
shell.

Config JSON (rendered upstream):
  {
    "job_id": "lint-alu",
    "command": ["slang", "--lint-only", "-f", "file_list.f"],   # argv list (preferred)
    # or "command": "slang --lint-only ..."  (string; run via shell only if shell=true)
    "shell": false,
    "cwd": "designs/foo/rtl",
    "timeout_s": 900,
    "env": {"EXTRA": "1"},                 # merged over os.environ
    "declared_typed_status": "unknown",    # pass-through; runner does not compute it
    "log_dir": "designs/foo/rtl/logs",     # where raw logs are written
    "expect_rc": 0                          # optional: informational only, not a verdict
  }

Subcommand: run --config <job.json>
Fail-closed typed_status on the *runner envelope*: pass | fail | tool_error | not_run |
partial | unknown. (The job's own verdict is carried separately in declared_typed_status.)

External wall-clock watchdog (O5, HV-HARNESS-SWEEP-01): `subprocess.run(..., timeout=...)` only
kills the immediate child, not its spawned EDA subprocesses — JasperGold's `set_per_property_time_limit`
is advisory (observed properties running 12× the limit). When `enforce_wall_clock=true` the runner
starts the command in its OWN process group (start_new_session=True) and, on timeout, sends SIGTERM
to the whole group then SIGKILL after WALL_CLOCK_GRACE_S; the envelope reports runner_status="fail"
+ timed_out=true + timeout_reason="WALL_CLOCK_KILLED" (NEVER pass/PROVEN). The config flag is opt-in
so non-jg runs are unaffected; bb-invoke-jaspergold sets it.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import signal
import subprocess
import tempfile
import time
from pathlib import Path

_HERE = Path(__file__).resolve()
HARNESS_ROOT = _HERE.parents[2]

VALID_STATUS = {"pass", "fail", "tool_error", "not_run", "partial", "unknown"}

# Grace period (seconds) between SIGTERM and SIGKILL when wall-clock-killing a process group.
WALL_CLOCK_GRACE_S = 5


def _atomic_write_text(target: Path, data: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    lock_path = target.with_suffix(target.suffix + ".lock")
    fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        tmp = tempfile.NamedTemporaryFile(
            "w", encoding="utf-8", dir=str(target.parent),
            prefix=target.name + ".", suffix=".tmp", delete=False)
        try:
            tmp.write(data)
            tmp.flush()
            os.fsync(tmp.fileno())
        finally:
            tmp.close()
        os.replace(tmp.name, target)
        dirfd = os.open(str(target.parent), os.O_DIRECTORY)
        try:
            os.fsync(dirfd)
        finally:
            os.close(dirfd)
    finally:
        fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)


def _load_config(config_path: Path) -> dict:
    return json.loads(config_path.read_text(encoding="utf-8"))


def _kill_process_group(proc: subprocess.Popen, grace_s: int = WALL_CLOCK_GRACE_S) -> str | None:
    """Wall-clock kill: SIGTERM the whole process group, wait grace_s, then SIGKILL.
    Returns the terminating signal name actually delivered (best-effort). The Popen must
    have been started with start_new_session=True so proc.pid is the group leader."""
    pgid = None
    try:
        pgid = os.getpgid(proc.pid)
    except (ProcessLookupError, OSError):
        pgid = proc.pid
    delivered = None
    for sig, name in ((signal.SIGTERM, "SIGTERM"), (signal.SIGKILL, "SIGKILL")):
        try:
            os.killpg(pgid, sig)
        except (ProcessLookupError, OSError):
            pass
        try:
            proc.wait(timeout=grace_s if sig == signal.SIGTERM else 1)
            delivered = name
            break
        except subprocess.TimeoutExpired:
            delivered = name  # escalate; final wait below confirms
    try:
        proc.wait(timeout=1)
    except subprocess.TimeoutExpired:
        pass
    return delivered


def _run_with_wall_clock(command, use_shell: bool, cwd: str | None, env: dict,
                         timeout_s: int) -> tuple[int | None, str, str, bool, str | None]:
    """Run command in its own process group + enforce a wall-clock timeout that kills the
    whole group (SIGTERM→SIGKILL). Returns (rc, stdout, stderr, timed_out, term_signal).
    NEVER reports success on timeout — the caller must mark the envelope fail on timed_out."""
    proc = subprocess.Popen(
        command, shell=use_shell, cwd=cwd, env=env,
        start_new_session=True,  # proc.pid becomes the process-group leader
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
    )
    timed_out = False
    term_signal = None
    try:
        stdout, stderr = proc.communicate(timeout=timeout_s)
        return proc.returncode, stdout or "", stderr or "", False, None
    except subprocess.TimeoutExpired:
        timed_out = True
        term_signal = _kill_process_group(proc)
        # drain whatever was captured before the kill
        try:
            stdout, stderr = proc.communicate(timeout=2)
        except subprocess.TimeoutExpired:
            stdout, stderr = "", ""
        return proc.returncode, stdout or "", stderr or "", timed_out, term_signal


def _validate_config(cfg: dict) -> str | None:
    """Return an error string if the config is unusable, else None."""
    if "command" not in cfg:
        return "config missing required 'command'"
    cmd = cfg["command"]
    if isinstance(cmd, list):
        if not cmd or not all(isinstance(x, str) for x in cmd):
            return "'command' list must be a non-empty list of strings"
    elif isinstance(cmd, str):
        if not cmd.strip():
            return "'command' string is empty"
        if not cfg.get("shell", False):
            return "'command' is a string but 'shell' is not true (refuse to split ambiguously)"
    else:
        return "'command' must be a list of strings or a string"
    ds = cfg.get("declared_typed_status", "unknown")
    if ds not in VALID_STATUS:
        return f"declared_typed_status '{ds}' not one of {sorted(VALID_STATUS)}"
    return None


def run_job(config_path: Path) -> dict:
    if not config_path.is_file():
        return {"runner_status": "tool_error", "error": f"config not found: {config_path}"}
    try:
        cfg = _load_config(config_path)
    except Exception as exc:  # noqa: BLE001
        return {"runner_status": "tool_error", "error": f"cannot parse config: {exc}"}

    err = _validate_config(cfg)
    if err:
        return {"runner_status": "tool_error", "error": err}

    job_id = cfg.get("job_id", "job")
    command = cfg["command"]
    use_shell = bool(cfg.get("shell", False))
    cwd = cfg.get("cwd")
    timeout_s = cfg.get("timeout_s", 900)
    declared = cfg.get("declared_typed_status", "unknown")
    # opt-in wall-clock enforcement (process-group + SIGTERM/SIGKILL). Used by
    # bb-invoke-jaspergold where the tool's own per-property limit is advisory.
    enforce_wall_clock = bool(cfg.get("enforce_wall_clock", False))
    log_dir = Path(cfg.get("log_dir") or (Path(cwd) if cwd else Path("."))) / "job_logs"

    env = dict(os.environ)
    if isinstance(cfg.get("env"), dict):
        env.update({str(k): str(v) for k, v in cfg["env"].items()})

    if cwd and not Path(cwd).is_dir():
        return {"runner_status": "not_run", "job_id": job_id,
                "error": f"cwd does not exist: {cwd}", "declared_typed_status": declared}

    started = time.time()
    timed_out = False
    term_signal = None
    timeout_reason = None
    rc = None
    stdout, stderr = "", ""
    try:
        if enforce_wall_clock:
            rc, stdout, stderr, timed_out, term_signal = _run_with_wall_clock(
                command, use_shell, cwd, env, timeout_s)
            if timed_out:
                timeout_reason = "WALL_CLOCK_KILLED"
        else:
            proc = subprocess.run(
                command, shell=use_shell, cwd=cwd, env=env,
                capture_output=True, text=True, timeout=timeout_s,
            )
            rc = proc.returncode
            stdout, stderr = proc.stdout, proc.stderr
            # negative rc == killed by signal N (POSIX subprocess convention)
            if rc is not None and rc < 0:
                term_signal = _signal_name(-rc)
    except subprocess.TimeoutExpired as exc:
        timed_out = True
        stdout = exc.stdout or ""
        stderr = (exc.stderr or "")
        if isinstance(stdout, bytes):
            stdout = stdout.decode("utf-8", "replace")
        if isinstance(stderr, bytes):
            stderr = stderr.decode("utf-8", "replace")
    except FileNotFoundError as exc:
        return {"runner_status": "tool_error", "job_id": job_id,
                "error": f"command not found: {exc}", "declared_typed_status": declared}
    except Exception as exc:  # noqa: BLE001
        return {"runner_status": "tool_error", "job_id": job_id,
                "error": f"execution failed: {exc}", "declared_typed_status": declared}
    duration = time.time() - started

    # write raw logs
    log_dir.mkdir(parents=True, exist_ok=True)
    stdout_path = log_dir / f"{job_id}.stdout.log"
    stderr_path = log_dir / f"{job_id}.stderr.log"
    _atomic_write_text(stdout_path, stdout)
    _atomic_write_text(stderr_path, stderr)

    # runner envelope status: describes EXECUTION only, never the tool's own verdict.
    if timed_out:
        runner_status = "fail"
    elif rc is None:
        runner_status = "not_run"
    elif term_signal is not None:
        runner_status = "fail"
    else:
        runner_status = "pass"  # the process ran to completion; verdict is declared_typed_status

    result = {
        "runner_status": runner_status,
        "job_id": job_id,
        "command": command,
        "shell": use_shell,
        "cwd": cwd,
        "rc": rc,
        "expect_rc": cfg.get("expect_rc"),
        "timed_out": timed_out,
        "timeout_s": timeout_s,
        "timeout_reason": timeout_reason,
        "terminating_signal": term_signal,
        "duration_s": round(duration, 3),
        "enforce_wall_clock": enforce_wall_clock,
        # pass-through — the runner does NOT interpret pass/fail beyond this:
        "declared_typed_status": declared,
        "stdout_log": str(stdout_path),
        "stderr_log": str(stderr_path),
        "stdout_bytes": len(stdout.encode("utf-8")),
        "stderr_bytes": len(stderr.encode("utf-8")),
    }
    # write the normalized result next to the logs
    result_path = log_dir / f"{job_id}.result.json"
    _atomic_write_text(result_path, json.dumps(result, indent=2, ensure_ascii=False))
    result["result_path"] = str(result_path)
    return result


def _signal_name(signum: int) -> str:
    try:
        return signal.Signals(signum).name
    except (ValueError, AttributeError):
        return f"SIG{signum}"


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL job runner — single tool-invocation entry (run a rendered lint/elab job).")
    ap.add_argument("subcommand", choices=["run"])
    ap.add_argument("--config", required=True, help="rendered job config JSON")
    args = ap.parse_args()

    result = run_job(Path(args.config))
    print(json.dumps(result, indent=2, ensure_ascii=False))
    rs = result.get("runner_status")
    if rs == "pass":
        return 0
    if rs == "tool_error":
        return 2
    if rs == "not_run":
        return 3
    return 1  # fail (timeout / signal)


if __name__ == "__main__":
    raise SystemExit(main())
