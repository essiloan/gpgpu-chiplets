#!/home/s8/Babel/.venv/bin/python
"""synth_event.py — append-only event journal for one synthesis flow.

`events.jsonl` (under designs/<name>/synthesis/) is the durable, rebuildable record of
every state transition. The mutable synthesis_flow_state.json snapshot is rebuilt from
it; agent transcript/resume is an optimization, NOT a recovery prerequisite (refactor
plan §11.3). Only synth_event.append() writes here — hooks never do (parallel-hook race,
§4.15). Each line carries a monotonic seq + prev_hash for tamper/continuity detection.

Mirrors pd_event_journal.py with synthesis-specific event names + candidate identity
keys (logic_candidate_id / release_candidate_id / constraint_revision).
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
                # Corrupt tail — do not silently rewrite history; start a fresh seq run.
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
    out: list[dict] = []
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
    recovery path when synthesis_flow_state.json is missing or suspect (refactor plan §11.3)."""
    events = replay(events_path)
    flow_id = events[0]["flow_id"] if events else ""
    stages: dict[str, dict] = {}
    invalidated: list[dict] = []
    status = "running"
    active_logic = None
    active_release = None
    accepted_release = None
    design_iter = 0
    for e in events:
        ev = e.get("event")
        stg = e.get("stage")
        if ev == "STAGE_ACCEPTED" and stg:
            entry = {"status": "passed", "report": e.get("artifact")}
            stages[stg] = {**(stages.get(stg) or {}), **entry}
        elif ev == "STAGE_FAILED" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "failed", "report": e.get("artifact")}
            status = "failed"
        elif ev == "STAGE_BLOCKED" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "blocked"}
            status = "blocked"
        elif ev == "STAGE_STALE" and stg:
            invalidated.append({"stage": stg, "reason": e.get("reason", "stale")})
            stages[stg] = {**(stages.get(stg) or {}), "status": "stale"}
        elif ev == "CANDIDATE_SEALED":
            active_logic = e.get("logic_candidate_id", active_logic)
            design_iter = max(design_iter, int(e.get("design_iteration") or 0))
        elif ev == "RELEASE_CANDIDATE_DERIVED":
            active_release = e.get("release_candidate_id", active_release)
        elif ev == "FANIN_ACCEPTED":
            accepted_release = e.get("release_candidate_id", active_release)
            status = "CANDIDATE_ACCEPTED"
        elif ev == "PROMOTED":
            status = "READY_FOR_PD"
        elif ev == "FLOW_PASSED":
            status = "passed"
        elif ev == "FLOW_FAILED":
            status = "failed"
        elif ev == "FLOW_ESCALATED":
            status = "ESCALATED"
    return {
        "flow_id": flow_id, "status": status,
        "active_logic_candidate_id": active_logic,
        "active_release_candidate_id": active_release,
        "accepted_release_candidate_id": accepted_release,
        "design_iteration_count": design_iter,
        "stages": stages, "invalidated": invalidated,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis flow event journal append/replay.")
    ap.add_argument("--events", required=True, help="path to events.jsonl")
    ap.add_argument("--flow-id", required=True)
    ap.add_argument("--event", default=None)
    ap.add_argument("--stage", default=None)
    ap.add_argument("--logic-candidate-id", default=None)
    ap.add_argument("--release-candidate-id", default=None)
    ap.add_argument("--constraint-revision", default=None)
    ap.add_argument("--design-iteration", type=int, default=None)
    ap.add_argument("--artifact", default=None)
    ap.add_argument("--reason", default=None)
    ap.add_argument("--replay", action="store_true", help="print the journal and exit (no append)")
    ap.add_argument("--rebuild", action="store_true", help="rebuild + print the state snapshot from the journal")
    args = ap.parse_args()
    if args.replay:
        print(json.dumps(replay(args.events), indent=2)); return 0
    if args.rebuild:
        print(json.dumps(rebuild_state_snapshot(args.events), indent=2)); return 0
    if not args.event:
        ap.error("--event (or --replay/--rebuild) is required")
    rec = append(args.events, args.flow_id, args.event, stage=args.stage,
                 logic_candidate_id=args.logic_candidate_id,
                 release_candidate_id=args.release_candidate_id,
                 constraint_revision=args.constraint_revision,
                 design_iteration=args.design_iteration, artifact=args.artifact,
                 reason=args.reason)
    print(json.dumps(rec, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
