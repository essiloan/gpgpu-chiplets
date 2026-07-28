#!/home/s8/Babel/.venv/bin/python
"""pd_resource_lock.py — OS-level advisory resource lock for PD EDA slots.

The split flow allows several read-only workers but the server has finite EDA resources:
at most one Innovus process and one Conformal process at a time (plan §12.3/§12.5). This
module serializes them with fcntl.flock — which the OS auto-releases if the holder process
dies, so a crashed worker cannot hold the slot forever. A sidecar JSON records owner/PID/
host/heartbeat for diagnostics; the FLOCK is the truth, the JSON is not (§4.15 hooks-are-
not-state rule).

API:
  acquire(resource, owner, wait_s=0) -> dict   # non-blocking by default; takes over a stale slot
  heartbeat(resource) -> dict                  # bump last_heartbeat
  release(resource) -> dict
  status(resource) -> dict                     # {held, by_pid_alive, info}
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import socket
import time
from pathlib import Path

_DEFAULT_DIR = Path(".claude/run_artifacts/pd_locks")
RESOURCES = {"innovus_slot", "conformal_slot"}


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
        os.kill(pid, 0)  # signal 0 = existence check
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
    """Acquire a slot. Non-blocking unless wait_s>0. A slot whose holder PID is dead on
    this host is taken over (the OS already released the flock). Returns {acquired, ...}."""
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
        # not acquired — is the holder alive?
        info = _read_info(info_path)
        if info and info.get("host") == socket.gethostname() and not _pid_alive(info.get("pid")):
            # stale holder on this host — flock already released by OS on its death; retry wins
            time.sleep(0.05)
            continue
        if wait_s > 0 and time.time() < deadline:
            time.sleep(0.2)
            continue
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
    # best-effort info clear (only the current holder should do this)
    info = _read_info(info_path)
    if info and info.get("pid") == os.getpid():
        info_path.unlink(missing_ok=True)
    return {"released": True, "resource": resource}


def status(root: str | Path, resource: str) -> dict:
    lock_path, info_path = _paths(root, resource)
    info = _read_info(info_path)
    # flock test: try a shared non-blocking acquire
    held = True
    try:
        fd = os.open(lock_path, os.O_RDWR | os.O_CREAT, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_SH | fcntl.LOCK_NB)
            held = False
            fcntl.flock(fd, fcntl.LOCK_UN)
        except BlockingIOError:
            held = True
        os.close(fd)
    except OSError:
        held = False
    return {"resource": resource, "held": held, "info": info,
            "holder_pid_alive": (info and _pid_alive(info.get("pid"))) or False}


def main() -> int:
    ap = argparse.ArgumentParser(description="PD EDA resource lock (innovus/conformal slots).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--resource", required=True, choices=sorted(RESOURCES))
    ap.add_argument("--owner", default=None)
    ap.add_argument("--flow-id", default="")
    ap.add_argument("--acquire", action="store_true")
    ap.add_argument("--release", action="store_true")
    ap.add_argument("--heartbeat", action="store_true")
    ap.add_argument("--status", action="store_true")
    ap.add_argument("--wait", type=float, default=0)
    args = ap.parse_args()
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
    ap.error("specify --acquire/--release/--heartbeat/--status")


if __name__ == "__main__":
    raise SystemExit(main())
