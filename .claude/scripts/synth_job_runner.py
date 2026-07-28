#!/home/s8/Babel/.venv/bin/python
"""synth_job_runner.py — EDA resource lock + job record for the synthesis flow.

Long EDA processes are NOT held by an agent's natural-language context (refactor plan
§13.5). Each run goes through this runner: it acquires an OS-level advisory slot (fcntl
flock, auto-released if the holder dies), records a command_digest so crash/recovery can
decide reuse-vs-rerun, sidecars a heartbeat, and writes a synth_job manifest.

Resource classes (baseline semaphore = 1 each; raise only after license/memory telemetry):
  genus_slot | jasper_slot | conformal_slot | innovus_timing_slot | joules_or_xcelium_slot

The FLOCK is the truth; the sidecar JSON is diagnostics only (hooks-are-not-state, §4.15).
A crashed worker's slot is taken over by the next acquire (the OS released the flock on
death). An expired lease permits ONLY reconcile/kill-or-adopt — never a second identical
EDA job (refactor plan §13.5/§19.3). Mirrors pd_resource_lock.py.
"""
from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
import socket
import time
from datetime import datetime, timezone
from pathlib import Path

RESOURCES = {"genus_slot", "jasper_slot", "conformal_slot", "innovus_timing_slot", "joules_or_xcelium_slot"}
_DEFAULT_DIR = Path(".claude/run_artifacts/synth_locks")


def _locks_dir(root: str | Path = ".") -> Path:
    d = Path(root) / _DEFAULT_DIR
    d.mkdir(parents=True, exist_ok=True)
    return d


def _paths(root: str | Path, resource: str):
    base = _locks_dir(root) / resource
    return base.with_suffix(".lock"), base.with_suffix(".json")


def _pid_alive(pid: int | None) -> bool:
    if not pid:
        return False
    try:
        os.kill(pid, 0)
        return True
    except (OSError, ProcessLookupError):
        return False


def _read_info(info_path: Path) -> dict | None:
    if not info_path.is_file():
        return None
    try:
        return json.loads(info_path.read_text())
    except Exception:  # noqa: BLE001
        return None


def acquire(root: str | Path, resource: str, owner: str, *, flow_id: str = "", wait_s: float = 0) -> dict:
    if resource not in RESOURCES:
        raise ValueError(f"unknown resource {resource!r}; known: {sorted(RESOURCES)}")
    lock_path, info_path = _paths(root, resource)
    deadline = time.time() + wait_s if wait_s > 0 else 0
    while True:
        fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            acquired = True
        except BlockingIOError:
            acquired = False
            os.close(fd)
        if acquired:
            info = {"resource": resource, "owner": owner, "flow_id": flow_id,
                    "pid": os.getpid(), "host": socket.gethostname(),
                    "started_at": time.time(), "last_heartbeat": time.time()}
            info_path.write_text(json.dumps(info, indent=2))
            return {"acquired": True, "resource": resource, "owner": owner,
                    "lock_fd": fd, "info_path": str(info_path)}
        info = _read_info(info_path)
        if info and info.get("host") == socket.gethostname() and not _pid_alive(info.get("pid")):
            time.sleep(0.05); continue  # stale holder — OS already released the flock
        if wait_s > 0 and time.time() < deadline:
            time.sleep(0.2); continue
        return {"acquired": False, "resource": resource, "holder": info}


def heartbeat(root: str | Path, resource: str) -> dict:
    _, info_path = _paths(root, resource)
    info = _read_info(info_path)
    if not info:
        return {"ok": False, "error": "no holder info"}
    info["last_heartbeat"] = time.time()
    info_path.write_text(json.dumps(info, indent=2))
    return {"ok": True, "last_heartbeat": info["last_heartbeat"]}


def release(root: str | Path, resource: str, lock_fd: int | None = None) -> dict:
    _, info_path = _paths(root, resource)
    if lock_fd is not None:
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_UN)
            os.close(lock_fd)
        except OSError:
            pass
    info = _read_info(info_path)
    if info and info.get("pid") == os.getpid():
        info_path.unlink(missing_ok=True)
    return {"released": True, "resource": resource}


def status(root: str | Path, resource: str) -> dict:
    lock_path, info_path = _paths(root, resource)
    info = _read_info(info_path)
    held = True
    try:
        fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_SH | fcntl.LOCK_NB); held = False
            fcntl.flock(fd, fcntl.LOCK_UN)
        except BlockingIOError:
            held = True
        os.close(fd)
    except OSError:
        held = False
    return {"resource": resource, "held": held, "info": info,
            "holder_pid_alive": (info and _pid_alive(info.get("pid"))) or False}


def command_digest(command: list[str], script_path: str | None = None, key_input_hashes: list[str] | None = None) -> str:
    """sha256 over the resolved command + script + key input hashes. A completed result
    manifest with this digest is reused on recovery; a PID/agent resume alone is NOT
    completion evidence (refactor plan §13.5)."""
    body = json.dumps({"command": command, "script_sha_prefix": (hashlib.sha256(Path(script_path).read_bytes()).hexdigest()[:16] if script_path and Path(script_path).is_file() else None),
                       "key_inputs": sorted(key_input_hashes or [])}, sort_keys=True)
    return hashlib.sha256(body.encode()).hexdigest()[:32]


def record_job(root: str | Path, design: str, *, job_id: str, command_digest: str, stage: str,
               resource_class: str, lease_id: str, native_log_path: str | None = None,
               result_manifest_path: str | None = None, status_: str = "queued") -> dict:
    """Write a synth_job manifest under designs/<name>/synthesis/jobs/. result_manifest_path
    stays null until the run lands a valid manifest — an API/subagent exception with no
    manifest must NOT be interpreted as a stage pass (refactor plan §19.4)."""
    jdir = Path(root) / "designs" / design / "synthesis" / "jobs"
    jdir.mkdir(parents=True, exist_ok=True)
    job = {"job_id": job_id, "command_digest": command_digest, "stage": stage,
           "resource_class": resource_class, "lease_id": lease_id,
           "lease_expires_at": None, "status": status_, "heartbeat_path": None,
           "native_log_path": native_log_path, "result_manifest_path": result_manifest_path,
           "started_at": datetime.now(timezone.utc).isoformat() if status_ == "running" else None,
           "ended_at": None}
    (jdir / f"{job_id}.json").write_text(json.dumps(job, indent=2))
    return job


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis EDA resource lock + job record.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", default=None)
    ap.add_argument("--resource", default=None, choices=sorted(RESOURCES))
    ap.add_argument("--owner", default=None)
    ap.add_argument("--flow-id", default="")
    ap.add_argument("--acquire", action="store_true")
    ap.add_argument("--release", action="store_true")
    ap.add_argument("--heartbeat", action="store_true")
    ap.add_argument("--status", action="store_true")
    ap.add_argument("--wait", type=float, default=0)
    ap.add_argument("--command-digest", action="store_true")
    ap.add_argument("--command", default=None, help="space-separated command (with --command-digest)")
    args = ap.parse_args()
    if args.command_digest:
        toks = args.command.split() if args.command else []
        print(json.dumps({"command_digest": command_digest(toks)}))
        return 0
    if not args.resource:
        ap.error("--resource is required for lock ops")
    if args.status:
        print(json.dumps(status(args.root, args.resource), indent=2)); return 0
    if args.heartbeat:
        print(json.dumps(heartbeat(args.root, args.resource), indent=2)); return 0
    if args.release:
        print(json.dumps(release(args.root, args.resource), indent=2)); return 0
    if args.acquire:
        if not args.owner:
            ap.error("--owner required with --acquire")
        r = acquire(args.root, args.resource, args.owner, flow_id=args.flow_id, wait_s=args.wait)
        print(json.dumps({k: v for k, v in r.items() if k != "lock_fd"}, indent=2))
        if r["acquired"]:
            release(args.root, args.resource, r.get("lock_fd"))  # CLI is one-shot
        return 0 if r["acquired"] else 1
    ap.error("specify --acquire/--release/--heartbeat/--status/--command-digest")


if __name__ == "__main__":
    raise SystemExit(main())
