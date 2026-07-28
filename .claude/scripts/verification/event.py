#!/home/s8/Babel/.venv/bin/python
"""event.py — append-only event journal for one verification flow (refactor plan §8.4/§14.4).

`designs/<name>/verification/events.jsonl` is the durable, rebuildable record of every
verification state transition. The mutable verification_flow_state.json snapshot (see
state.py) is rebuilt from it; an agent transcript/resume is an optimization, NOT a recovery
prerequisite (refactor plan §11.3). Only append() writes here — hooks never do
(parallel-hook race, §14.4).

Each line conforms to verification_flow_event.schema.json:
    {seq, ts, kind, prev_hash, flow_id?, payload?}
- seq is monotonic (max(existing)+1);
- prev_hash chains to the sha256 of the prior raw line (null for seq 1);
- replay() raises on a seq gap or a broken prev_hash chain so a recovery audit can tell a
  clean journal from a tampered/truncated one.

Retries / new attempts append NEW events; history is NEVER rewritten (§8.4/§14.4). Mirrors
synth_event.py, adapted to the verification schema field names (ts/kind/payload).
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


def append(events_path: str | Path, flow_id: str, kind: str, payload: dict | None = None) -> dict:
    """Append one event. seq = max(existing)+1; prev_hash = sha256 of the prior raw line."""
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
                # Corrupt tail — do NOT silently rewrite history; continue after it.
                seq = len(lines) + 1
                prev_hash = _hash_line(lines[-1])
    record = {"seq": seq, "ts": _now(), "flow_id": flow_id, "kind": kind,
              "prev_hash": prev_hash, "payload": payload or {}}
    line = json.dumps(record, ensure_ascii=False, sort_keys=False)
    with open(p, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    return record


def replay(events_path: str | Path) -> list[dict]:
    """Read the whole journal in order. Raises on a seq gap or a broken prev_hash chain."""
    p = Path(events_path)
    if not p.is_file():
        return []
    out: list[dict] = []
    prev_hash = None
    expected_seq = 1
    for raw in p.read_text().splitlines():
        if not raw.strip():
            continue
        rec = json.loads(raw)  # raises on a corrupt line
        if rec.get("seq") != expected_seq:
            raise ValueError(f"journal seq gap/break: expected {expected_seq}, got {rec.get('seq')}")
        if rec.get("prev_hash") != prev_hash:
            raise ValueError(f"journal prev_hash mismatch at seq {rec.get('seq')} — possible tamper/truncation")
        out.append(rec)
        prev_hash = _hash_line(raw)
        expected_seq += 1
    return out


def rebuild_state_snapshot(events_path: str | Path) -> dict:
    """Reconstruct the stages{} view + flow status from the journal — the recovery path when
    verification_flow_state.json is missing or suspect (refactor plan §11.3). Event kinds
    mirror the state FSM: STAGE_* set per-stage status; FLOW_* / FANIN_ACCEPTED / PROMOTED
    move the overall flow status."""
    events = replay(events_path)
    flow_id = events[0].get("flow_id") if events else ""
    stages: dict[str, dict] = {}
    status = "NEW"
    verif_candidate = None
    rtl_candidate = None
    for e in events:
        kind = e.get("kind")
        pl = e.get("payload") or {}
        stg = pl.get("stage")
        if kind == "STAGE_ACCEPTED" and stg:
            stages[stg] = {"status": "passed", "updated_at": e.get("ts")}
        elif kind == "STAGE_FAILED" and stg:
            stages[stg] = {"status": "failed", "updated_at": e.get("ts")}
        elif kind == "STAGE_BLOCKED" and stg:
            stages[stg] = {"status": "blocked", "updated_at": e.get("ts")}
        elif kind == "STAGE_STALE" and stg:
            stages[stg] = {"status": "stale", "updated_at": e.get("ts")}
        elif kind == "STAGE_STATUS" and stg:
            stages[stg] = {"status": pl.get("status", "unknown"), "updated_at": e.get("ts")}
        elif kind == "CANDIDATE_SEALED":
            verif_candidate = pl.get("verif_candidate_id", verif_candidate)
            rtl_candidate = pl.get("rtl_candidate_id", rtl_candidate)
        elif kind == "FLOW_STATUS":
            status = pl.get("status", status)
        elif kind == "FANIN_ACCEPTED":
            status = "RELEASE_AUDITED"
        elif kind == "PROMOTED":
            status = "ACCEPTED"
        elif kind == "FLOW_ESCALATED":
            status = pl.get("status", "BLOCKED_INPUT")
    return {
        "flow_id": flow_id, "status": status,
        "verif_candidate_id": verif_candidate, "rtl_candidate_id": rtl_candidate,
        "stages": stages,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Verification flow event journal append/replay (§11.3).")
    ap.add_argument("--events", required=True, help="path to events.jsonl")
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--kind", default=None, help="typed event name (STAGE_ACCEPTED, FANIN_ACCEPTED, ...)")
    ap.add_argument("--payload-json", default=None, help="inline JSON payload object")
    ap.add_argument("--replay", action="store_true", help="print the journal and exit (no append)")
    ap.add_argument("--rebuild", action="store_true", help="rebuild + print the state snapshot")
    args = ap.parse_args()

    if args.replay:
        try:
            print(json.dumps({"valid": True, "events": replay(args.events)}, indent=2, ensure_ascii=False))
            return 0
        except (ValueError, json.JSONDecodeError) as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
    if args.rebuild:
        try:
            print(json.dumps({"valid": True, "snapshot": rebuild_state_snapshot(args.events)}, indent=2, ensure_ascii=False))
            return 0
        except (ValueError, json.JSONDecodeError) as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
    if not args.kind:
        print(json.dumps({"valid": False, "error": "--kind (or --replay/--rebuild) is required"}))
        return 1
    if not args.flow_id:
        print(json.dumps({"valid": False, "error": "--flow-id is required to append"}))
        return 1
    payload = {}
    if args.payload_json:
        try:
            payload = json.loads(args.payload_json)
        except json.JSONDecodeError as e:
            print(json.dumps({"valid": False, "error": f"PAYLOAD_UNPARSEABLE: {e}"}))
            return 1
    rec = append(args.events, args.flow_id, args.kind, payload)
    print(json.dumps({"valid": True, "event": rec}, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
