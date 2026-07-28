#!/home/s8/Babel/.venv/bin/python
"""state.py — atomic verification flow-state machine writer/reader (refactor plan §8.4/§14.3).

`designs/<name>/verification/verification_flow_state.json` is the mutable snapshot of one
verification run — the ONLY file agents read to learn "what stage, what candidate, what's
stale". It is written ONLY here (atomic: fcntl.flock + fsync + os.replace); agents/hooks
never Edit it directly (refactor plan §11.2). The append-only events.jsonl (see event.py)
is the durable truth; this snapshot is rebuilt from it.

Flow states (§8.4):
    NEW -> PREFLIGHTED -> CONTRACT_COMPILED -> ENV_QUALIFIED -> AUTHORING_READY
        -> DYNAMIC_COMPLETE -> FORMAL_COMPLETE -> COVERAGE_REVIEWED
        -> RELEASE_AUDITED -> ACCEPTED
plus terminal/off-nominal:
    BLOCKED_INPUT | BLOCKED_TOOL | FAILED_TECHNICAL | FAILED_INFRA
    | PARTIAL | CANCELLED | SUPERSEDED

FORBIDDEN: any transition from PARTIAL / UNKNOWN / NOT_RUN / TOOL_ERROR directly to
ACCEPTED (§8.4) — an accepted release must come through RELEASE_AUDITED from a clean
lineage, never a shortcut over incomplete evidence.

Per-stage {status, updated_at} conforms to verification_flow_state.schema.json (stages:
contract/env/test_package/dynamic/formal/coverage/release). `revision` is a
compare-and-swap counter: an update carrying a stale expected-revision is rejected (§14.3)
so two racing writers cannot clobber each other.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import tempfile
from datetime import datetime, timezone
from pathlib import Path

STATE_FILENAME = "verification_flow_state.json"

# Ordered happy-path flow FSM (§8.4).
FLOW_STATES = [
    "NEW", "PREFLIGHTED", "CONTRACT_COMPILED", "ENV_QUALIFIED", "AUTHORING_READY",
    "DYNAMIC_COMPLETE", "FORMAL_COMPLETE", "COVERAGE_REVIEWED", "RELEASE_AUDITED", "ACCEPTED",
]
OFF_NOMINAL = {
    "BLOCKED_INPUT", "BLOCKED_TOOL", "FAILED_TECHNICAL", "FAILED_INFRA",
    "PARTIAL", "CANCELLED", "SUPERSEDED",
}
ALL_FLOW_STATES = set(FLOW_STATES) | OFF_NOMINAL

# States from which a direct move to ACCEPTED is forbidden (§8.4). ACCEPTED is only legal
# from RELEASE_AUDITED.
_FORBID_TO_ACCEPTED_FROM = {"PARTIAL", "UNKNOWN", "NOT_RUN", "TOOL_ERROR",
                            "BLOCKED_INPUT", "BLOCKED_TOOL", "FAILED_TECHNICAL", "FAILED_INFRA"}

# Schema stage set + legal per-stage status values (verification_flow_state.schema.json).
STAGES = ["contract", "env", "test_package", "dynamic", "formal", "coverage", "release"]
STAGE_STATUSES = {"passed", "failed", "blocked", "stale", "partial", "not_run",
                  "tool_error", "unknown", "cancelled", "running"}


def _lock_path(state_path: Path) -> Path:
    return state_path.with_suffix(state_path.suffix + ".lock")


def state_path_for(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "verification" / STATE_FILENAME


def empty_state(flow_id: str, design_name: str, *, verif_candidate_id: str | None = None,
                rtl_candidate_id: str | None = None, run_tag: str | None = None,
                event_journal: str | None = None) -> dict:
    return {
        "schema_version": "1.0",
        "flow_id": flow_id,
        "design_name": design_name,
        "run_tag": run_tag,
        "verif_candidate_id": verif_candidate_id,
        "rtl_candidate_id": rtl_candidate_id,
        "status": "NEW",
        "stages": {s: {"status": "not_run", "updated_at": None} for s in STAGES},
        "revision": 0,
        "event_journal": event_journal,
        "last_updated": None,
    }


def load(state_path: str | Path) -> dict | None:
    p = Path(state_path)
    if not p.is_file():
        return None
    return json.loads(p.read_text())


def validate_flow_transition(cur: str, new: str) -> tuple[bool, str | None]:
    """Return (ok, reason). Enforces the §8.4 forbidden shortcuts to ACCEPTED. Off-nominal
    states are reachable from any non-terminal state; recovery back onto the happy path is
    allowed (e.g. FAILED_TECHNICAL -> DYNAMIC_COMPLETE after a fix)."""
    if new not in ALL_FLOW_STATES:
        return False, f"UNKNOWN_STATE:{new}"
    if new == "ACCEPTED" and cur != "RELEASE_AUDITED":
        return False, f"FORBIDDEN_ACCEPT_FROM:{cur}"
    if new == "ACCEPTED" and cur in _FORBID_TO_ACCEPTED_FROM:
        return False, f"FORBIDDEN_ACCEPT_FROM:{cur}"
    return True, None


def set_flow_status(state: dict, new_status: str) -> None:
    cur = state.get("status", "NEW")
    ok, reason = validate_flow_transition(cur, new_status)
    if not ok:
        raise ValueError(f"illegal verification flow transition {cur!r} -> {new_status!r}: {reason}")
    state["status"] = new_status


def set_stage(state: dict, stage: str, status: str) -> None:
    if stage not in STAGES:
        raise ValueError(f"unknown stage {stage!r}; known: {STAGES}")
    if status not in STAGE_STATUSES:
        raise ValueError(f"illegal stage status {status!r}; known: {sorted(STAGE_STATUSES)}")
    state.setdefault("stages", {})[stage] = {
        "status": status,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }


def save_cas(state_path: str | Path, state: dict, expected_revision: int | None) -> dict:
    """Compare-and-swap save (§14.3). If expected_revision is given and does not match the
    on-disk revision, the write is REJECTED (a racing writer already advanced it). On
    success revision is bumped by 1. Returns a result dict."""
    p = Path(state_path)
    lock = _lock_path(p)
    p.parent.mkdir(parents=True, exist_ok=True)
    with open(lock, "w") as lf:
        fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
        on_disk = load(p)
        cur_rev = (on_disk or {}).get("revision", 0)
        if expected_revision is not None and cur_rev != expected_revision:
            return {"valid": False, "error": "REVISION_MISMATCH",
                    "expected_revision": expected_revision, "actual_revision": cur_rev}
        state["revision"] = int(cur_rev) + 1
        state["last_updated"] = datetime.now(timezone.utc).isoformat()
        # inline atomic write (already holding the lock)
        fd, tmp = tempfile.mkstemp(dir=str(p.parent), prefix=p.name + ".", suffix=".tmp")
        try:
            with os.fdopen(fd, "w") as f:
                f.write(json.dumps(state, indent=2, ensure_ascii=False))
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, p)
        finally:
            try:
                if os.path.exists(tmp):
                    os.unlink(tmp)
            except OSError:
                pass
    return {"valid": True, "revision": state["revision"]}


def main() -> int:
    ap = argparse.ArgumentParser(description="Verification flow state atomic writer/reader (§8.4/§14.3).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--init", action="store_true")
    ap.add_argument("--show", action="store_true")
    ap.add_argument("--verif-candidate-id", default=None)
    ap.add_argument("--rtl-candidate-id", default=None)
    ap.add_argument("--run-tag", default=None)
    ap.add_argument("--event-journal", default=None)
    ap.add_argument("--set-flow-status", default=None, help=f"one of {FLOW_STATES} or off-nominal")
    ap.add_argument("--set-stage", default=None, choices=STAGES)
    ap.add_argument("--status", default=None, help=f"stage status: {sorted(STAGE_STATUSES)}")
    ap.add_argument("--expected-revision", type=int, default=None,
                    help="compare-and-swap guard; write rejected on mismatch")
    args = ap.parse_args()

    sp = state_path_for(args.root, args.design)
    state = load(sp)

    if args.init or state is None:
        if state is not None:
            print(json.dumps({"valid": False, "error": "state already exists; refusing re-init"}))
            return 1
        if state is None and not (args.init or args.flow_id):
            print(json.dumps({"valid": False, "error": "no state; pass --init or --flow-id"}))
            return 1
        flow_id = args.flow_id or f"VER-{args.design}-{datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')}"
        state = empty_state(flow_id, args.design, verif_candidate_id=args.verif_candidate_id,
                            rtl_candidate_id=args.rtl_candidate_id, run_tag=args.run_tag,
                            event_journal=args.event_journal)
        res = save_cas(sp, state, expected_revision=None)
        print(json.dumps({"valid": res["valid"], "action": "init", "path": str(sp),
                          "flow_id": flow_id, "revision": state.get("revision")}))
        return 0 if res["valid"] else 1

    if args.show:
        print(json.dumps(state, indent=2, ensure_ascii=False))
        return 0

    # Mutations (candidate binding, flow status, stage status) go through one CAS save.
    changed = False
    try:
        if args.verif_candidate_id is not None:
            state["verif_candidate_id"] = args.verif_candidate_id; changed = True
        if args.rtl_candidate_id is not None:
            state["rtl_candidate_id"] = args.rtl_candidate_id; changed = True
        if args.run_tag is not None:
            state["run_tag"] = args.run_tag; changed = True
        if args.set_flow_status:
            set_flow_status(state, args.set_flow_status); changed = True
        if args.set_stage:
            if not args.status:
                print(json.dumps({"valid": False, "error": "--set-stage requires --status"}))
                return 1
            set_stage(state, args.set_stage, args.status); changed = True
    except ValueError as e:
        print(json.dumps({"valid": False, "error": str(e)}))
        return 1

    if not changed:
        print(json.dumps(state, indent=2, ensure_ascii=False))
        return 0

    res = save_cas(sp, state, expected_revision=args.expected_revision)
    if not res["valid"]:
        print(json.dumps(res))
        return 1
    print(json.dumps({"valid": True, "action": "update", "revision": res["revision"],
                      "status": state["status"]}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
