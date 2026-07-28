#!/home/s8/Babel/.venv/bin/python
"""pd_event_journal.py — append-only event journal for one PD flow.

`pd_flow_events.jsonl` is the durable, rebuildable record of every state transition. The
mutable `pd_flow_state.json` snapshot is rebuilt from it; agent transcript/resume is an
optimization, NOT a recovery prerequisite (refactor plan §9.4/§9 R9).

Only pd_event_journal.append() writes here — hooks never do (parallel-hook race, §4.15).
Each line carries a monotonic seq + prev_hash for tamper/continuity detection.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _hash_line(line: str) -> str:
    return hashlib.sha256(line.encode()).hexdigest()


def append(events_path: str | Path, flow_id: str, event: str, **fields) -> dict:
    """Append one event. seq is max(existing)+1; prev_hash chains to the prior line."""
    p = Path(events_path)
    p.parent.mkdir(parents=True, exist_ok=True)
    seq = 1
    prev_hash = None
    if p.is_file():
        lines = [ln for ln in p.read_text().splitlines() if ln.strip()]
        if lines:
            try:
                last = json.loads(lines[-1])
                seq = int(last.get("seq", 0)) + 1
                prev_hash = _hash_line(lines[-1])
            except (json.JSONDecodeError, ValueError):
                # Corrupt tail — do not silently rewrite history; start a fresh seq run
                # keyed off whatever parsed last. Recovery audits the journal separately.
                seq = len(lines) + 1
    record = {"seq": seq, "time": _now(), "flow_id": flow_id, "event": event,
              "prev_hash": prev_hash, **fields}
    line = json.dumps(record, ensure_ascii=False, sort_keys=False)
    with open(p, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    return record


def replay(events_path: str | Path) -> list[dict]:
    """Read the whole journal in order. Raises on a seq gap or broken prev_hash chain
    so a recovery audit can distinguish a clean journal from a tampered/truncated one."""
    p = Path(events_path)
    if not p.is_file():
        return []
    out = []
    prev_hash = None
    expected_seq = 1
    for raw in p.read_text().splitlines():
        if not raw.strip():
            continue
        rec = json.loads(raw)  # raises on corrupt line
        if rec.get("seq") != expected_seq:
            raise ValueError(f"journal seq gap/break: expected {expected_seq}, got {rec.get('seq')}")
        if rec.get("prev_hash") != prev_hash:
            raise ValueError(f"journal prev_hash mismatch at seq {rec.get('seq')} — possible tamper/truncation")
        out.append(rec)
        prev_hash = _hash_line(raw)
        expected_seq += 1
    return out


def rebuild_state_snapshot(events_path: str | Path) -> dict:
    """Reconstruct the stages{} view + invalidations from the event journal. This is the
    recovery path when pd_flow_state.json is missing or suspect (plan §9.4)."""
    events = replay(events_path)
    flow_id = events[0]["flow_id"] if events else ""
    stages: dict[str, dict] = {}
    invalidated: list[dict] = []
    status = "running"
    for e in events:
        ev = e.get("event")
        stg = e.get("stage")
        if ev == "STAGE_ACCEPTED" and stg:
            entry = {"status": "passed", "report": e.get("artifact")}
            if "physical_revision" in e and e["physical_revision"] is not None:
                entry["physical_revision"] = e["physical_revision"]
            stages[stg] = {**(stages.get(stg) or {}), **entry}
        elif ev == "STAGE_FAILED" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "failed", "report": e.get("artifact")}
            status = "failed"
        elif ev == "STAGE_BLOCKED" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "blocked"}
            status = "blocked"
        elif ev == "STAGE_STALE" and stg:
            invalidated.append({"stage": stg,
                                "physical_revision": e.get("physical_revision"),
                                "reason": e.get("reason", "stale")})
            stages[stg] = {**(stages.get(stg) or {}), "status": "stale"}
        elif ev == "PHYSICAL_REVISION_BUMPED":
            pass  # tracked via stage physical_revision fields
        elif ev == "FLOW_PASSED":
            status = "passed"
        elif ev == "FLOW_FAILED":
            status = "failed"
    active_physical_revision = max(
        (s.get("physical_revision", 0) for s in stages.values() if isinstance(s, dict)),
        default=0,
    )
    return {
        "flow_id": flow_id,
        "status": status,
        "active_physical_revision": active_physical_revision,
        "active_floorplan_revision": stages.get("floorplan", {}).get("revision", 0) or 0,
        "physical_iteration_count": active_physical_revision,
        "stages": stages,
        "invalidated": invalidated,
        "open_change_requests": [],
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="PD flow event journal append/replay.")
    ap.add_argument("--events", required=True, help="path to pd_flow_events.jsonl")
    ap.add_argument("--flow-id", required=True)
    ap.add_argument("--event", required=True)
    ap.add_argument("--stage", default=None)
    ap.add_argument("--physical-revision", type=int, default=None)
    ap.add_argument("--artifact", default=None)
    ap.add_argument("--reason", default=None)
    ap.add_argument("--replay", action="store_true", help="print the journal and exit (no append)")
    args = ap.parse_args()
    if args.replay:
        print(json.dumps(replay(args.events), indent=2))
        return 0
    rec = append(args.events, args.flow_id, args.event, stage=args.stage,
                 physical_revision=args.physical_revision, artifact=args.artifact,
                 reason=args.reason)
    print(json.dumps(rec, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
