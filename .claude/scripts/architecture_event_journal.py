#!/home/s8/Babel/.venv/bin/python
"""architecture_event_journal.py — append-only hash-chained event journal for one arch flow.

`designs/<name>/architecture/events.jsonl` is the durable, rebuildable record of every
architecture state transition. The mutable architecture_flow_state.json snapshot is rebuilt
from it; agent transcript/resume is an optimization, NOT a recovery prerequisite. Only
architecture_event_journal.append() writes here — hooks never do (parallel-hook race).
Each line carries a monotonic seq + prev_hash (sha256 of the prior line; genesis = 64
zeros) for tamper/continuity detection.

Each line validates against architecture_event.schema.json. Mirrors rtl_event_journal.py
with architecture-specific event names + candidate identity keys.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

SCHEMA_NAME = "architecture_event.schema.json"
GENESIS_HASH = "0" * 64


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / SCHEMA_NAME).is_file():
            return anc
    return Path.cwd()


def _schema_path() -> Path:
    return _harness_root() / ".claude" / "schemas" / SCHEMA_NAME


def _validator():
    sp = _schema_path()
    if not sp.is_file():
        raise SystemExit(f"schema not found: {sp}")
    import jsonschema
    return jsonschema.Draft7Validator(json.loads(sp.read_text()))


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _hash_line(line: str) -> str:
    return hashlib.sha256(line.encode()).hexdigest()


def append(events_path: "str | Path", flow_id: str, event: str, **fields) -> dict:
    """Append one event. seq is max(existing)+1; prev_hash chains to the prior line
    (genesis = 64 zeros for the first line). The record is schema-validated BEFORE it is
    written — fail-closed, a malformed event never lands in the journal."""
    p = Path(events_path)
    p.parent.mkdir(parents=True, exist_ok=True)
    seq = 1
    prev_hash = GENESIS_HASH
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
    # Only carry recognized, non-null fields to keep additionalProperties:false happy.
    record = {"seq": seq, "time": _now(), "flow_id": flow_id, "event": event,
              "prev_hash": prev_hash}
    for k in ("stage", "architecture_candidate_id", "work_package_id", "attempt",
              "artifact", "reason", "release_id"):
        v = fields.get(k)
        if v is not None:
            record[k] = v
    line = json.dumps(record, ensure_ascii=False, sort_keys=False)
    _validator().validate(record)
    with open(p, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    return record


def verify(events_path: "str | Path") -> "list[dict]":
    """Rehash the whole chain in order. Raises on a seq gap or broken prev_hash chain so a
    recovery audit can distinguish a clean journal from a tampered/truncated one."""
    p = Path(events_path)
    if not p.is_file():
        return []
    out = []
    prev_hash = GENESIS_HASH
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


def tail(events_path: "str | Path", n: int = 10) -> "list[dict]":
    """Return the last n events (no chain verification — a quick read helper)."""
    p = Path(events_path)
    if not p.is_file():
        return []
    lines = [ln for ln in p.read_text().splitlines() if ln.strip()]
    out = []
    for raw in lines[-n:]:
        try:
            out.append(json.loads(raw))
        except json.JSONDecodeError:
            continue
    return out


def rebuild_state_snapshot(events_path: "str | Path") -> dict:
    """Reconstruct the stages{} view + invalidations from the event journal. This is the
    recovery path when architecture_flow_state.json is missing or suspect."""
    events = verify(events_path)
    flow_id = events[0]["flow_id"] if events else ""
    stages = {}
    invalidated = []
    user_gates = []
    status = "running"
    active_candidate = None
    accepted_candidate = None
    accepted_release_id = None
    released_at = None
    integrated_count = 0
    design_fix_routes = 0
    iteration_bumps = 0
    for e in events:
        ev = e.get("event")
        stg = e.get("stage")
        if ev == "IDEA_CONTRACT_FROZEN" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
        elif ev in ("PRD_CANDIDATE_SEALED", "SYSTEM_CANDIDATE_SEALED", "MODULE_CANDIDATE_SEALED") and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
        elif ev == "CANDIDATE_INTEGRATED":
            active_candidate = e.get("architecture_candidate_id", active_candidate)
            integrated_count += 1
            if stg:
                stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
        elif ev in ("STATIC_COMPLETED", "REVIEW_COMPLETED") and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
        elif ev == "DESIGN_ITERATION_BUMPED":
            iteration_bumps += 1
        elif ev == "FINDING_ROUTED":
            design_fix_routes += 1
        elif ev == "USER_GATE_OPENED":
            user_gates.append({"decision_id": e.get("reason"), "status": "waiting",
                               "artifact": e.get("artifact")})
        elif ev == "USER_GATE_RESOLVED":
            for g in user_gates:
                if g.get("decision_id") == e.get("reason"):
                    g["status"] = "resolved"
        elif ev == "CANDIDATE_INVALIDATED":
            invalidated.append({"stage": stg, "reason": e.get("reason", "stale")})
            if stg:
                stages[stg] = {**(stages.get(stg) or {}), "status": "stale"}
        elif ev == "RELEASE_VALIDATED" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
        elif ev == "CANDIDATE_PROMOTED":
            accepted_candidate = e.get("architecture_candidate_id", active_candidate)
            status = "RELEASED"
        elif ev == "RELEASE_PROMOTED":
            # The authoritative release-identity event: pins the minted release id and the
            # accepted candidate it promoted (may supersede an earlier CANDIDATE_PROMOTED
            # from a prior release attempt).
            accepted_release_id = e.get("release_id", accepted_release_id)
            accepted_candidate = e.get("architecture_candidate_id", accepted_candidate)
            released_at = e.get("time", released_at)
            status = "RELEASED"
        elif ev == "HANDOFF_WRITTEN":
            status = "HANDED_OFF"
    # design_iteration_count mirrors architecture_state.bump_design_iteration. Preference order,
    # most to least authoritative:
    #   1. DESIGN_ITERATION_BUMPED events — the durable, exact record (emitted by bump-iteration).
    #   2. FINDING_ROUTED count — legacy proxy: a routed blocking finding is what triggers a
    #      design-fix bump, so it tracks iterations far better than #CANDIDATE_INTEGRATED (which
    #      also fires on input-change re-integrations that do NOT consume the iteration budget).
    #   3. max(0, #CANDIDATE_INTEGRATED - 1) — oldest fallback for journals with neither signal.
    if iteration_bumps:
        design_iter = iteration_bumps
    elif design_fix_routes:
        design_iter = design_fix_routes
    else:
        design_iter = max(0, integrated_count - 1)
    snap = {
        "flow_id": flow_id, "status": status,
        "active_architecture_candidate_id": active_candidate,
        "accepted_architecture_candidate_id": accepted_candidate,
        "design_iteration_count": design_iter,
        "stages": stages, "invalidated": invalidated, "user_gates": user_gates,
    }
    if accepted_release_id is not None:
        snap["accepted_release_id"] = accepted_release_id
    if released_at is not None:
        snap["released_at"] = released_at
    return snap


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture flow event journal append/verify/tail.")
    ap.add_argument("--events", required=True, help="path to events.jsonl")
    ap.add_argument("--flow-id", default=None)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_ap = sub.add_parser("append", help="append one event (schema-validated)")
    p_ap.add_argument("--event", required=True)
    p_ap.add_argument("--stage", default=None)
    p_ap.add_argument("--architecture-candidate-id", default=None)
    p_ap.add_argument("--work-package-id", default=None)
    p_ap.add_argument("--artifact", default=None)
    p_ap.add_argument("--reason", default=None)

    p_v = sub.add_parser("verify", help="rehash the chain (raises on tamper); prints events")
    p_v.add_argument("--rebuild", action="store_true", help="print the rebuilt state snapshot instead")

    p_t = sub.add_parser("tail", help="print the last n events (no chain check)")
    p_t.add_argument("-n", type=int, default=10)

    args = ap.parse_args()

    if args.cmd == "append":
        if not args.flow_id:
            ap.error("append requires --flow-id")
        rec = append(args.events, args.flow_id, args.event, stage=args.stage,
                     architecture_candidate_id=args.architecture_candidate_id,
                     work_package_id=args.work_package_id,
                     artifact=args.artifact, reason=args.reason)
        print(json.dumps(rec, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "verify":
        try:
            events = verify(args.events)
        except ValueError as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        if args.rebuild:
            print(json.dumps(rebuild_state_snapshot(args.events), indent=2, ensure_ascii=False))
        else:
            print(json.dumps({"valid": True, "count": len(events), "events": events},
                             indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "tail":
        print(json.dumps(tail(args.events, args.n), indent=2, ensure_ascii=False))
        return 0

    ap.error("specify append|verify|tail")


if __name__ == "__main__":
    raise SystemExit(main())
