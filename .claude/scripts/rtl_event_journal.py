#!/home/s8/Babel/.venv/bin/python
"""rtl_event_journal.py — append-only hash-chained event journal for one RTL flow.

`designs/<name>/rtl/events.jsonl` is the durable, rebuildable record of every RTL state
transition. The mutable rtl_flow_state.json snapshot is rebuilt from it; agent
transcript/resume is an optimization, NOT a recovery prerequisite. Only
rtl_event_journal.append() writes here — hooks never do (parallel-hook race). Each line
carries a monotonic seq + prev_hash (sha256 of the prior line; genesis = 64 zeros) for
tamper/continuity detection.

Each line validates against rtl_flow_event.schema.json. Mirrors pd_event_journal.py /
synth_event.py with RTL-specific event names + candidate identity keys.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

SCHEMA_NAME = "rtl_flow_event.schema.json"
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


def append(events_path: str | Path, flow_id: str, event: str, **fields) -> dict:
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
    for k in ("stage", "rtl_candidate_id", "work_package_id", "attempt", "artifact", "reason"):
        v = fields.get(k)
        if v is not None:
            record[k] = v
    line = json.dumps(record, ensure_ascii=False, sort_keys=False)
    _validator().validate(record)
    with open(p, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    return record


def verify(events_path: str | Path) -> list[dict]:
    """Rehash the whole chain in order. Raises on a seq gap or broken prev_hash chain so
    a recovery audit can distinguish a clean journal from a tampered/truncated one."""
    p = Path(events_path)
    if not p.is_file():
        return []
    out: list[dict] = []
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


def tail(events_path: str | Path, n: int = 10) -> list[dict]:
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


def rebuild_state_snapshot(events_path: str | Path) -> dict:
    """Reconstruct the stages{} view + invalidations from the event journal. This is the
    recovery path when rtl_flow_state.json is missing or suspect.

    HV-MIRROR-01 (2026-07-23): also reconstructs (a) per-stage rtl_candidate_id mirrors from
    the id carried on each stage-touching event, (b) design_iteration_count via the same
    preference order architecture_event_journal uses, and (c) advances active_rtl_candidate_id
    to the promoted id on CANDIDATE_PROMOTED — so a resync repairs a stale active/stage mirror
    instead of leaving it behind (the RTLDEF-VER-010 failure mode)."""
    events = verify(events_path)
    flow_id = events[0]["flow_id"] if events else ""
    stages: dict[str, dict] = {}
    invalidated: list[dict] = []
    status = "running"
    active_candidate = None
    accepted_candidate = None
    last_seen_candidate = None
    integrated_count = 0
    iteration_bumps = 0
    design_fix_routes = 0

    def _stamp(stg: str, cid: str | None) -> None:
        """Record the candidate id on a stage's mirror when the event carries one."""
        if stg and cid:
            stages[stg] = {**(stages.get(stg) or {}), "rtl_candidate_id": cid}

    for e in events:
        ev = e.get("event")
        stg = e.get("stage")
        cid = e.get("rtl_candidate_id")
        # Track the most recent candidate id seen on ANY event, so a promotion event that
        # was emitted without an id (bare-CLI caller) still recovers the right accepted id.
        if cid:
            last_seen_candidate = cid
        if ev == "CONTRACT_FROZEN" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
            _stamp(stg, cid)
        elif ev == "CANDIDATE_INTEGRATED":
            integrated_count += 1
            active_candidate = cid or active_candidate
            if stg:
                stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
            _stamp(stg, cid)
        elif ev in ("STATIC_COMPLETED", "REVIEW_COMPLETED") and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
            _stamp(stg, cid)
        elif ev == "FINDING_ROUTED":
            # A finding routed back for a design fix is the durable design-iteration signal.
            design_fix_routes += 1
            _stamp(stg, cid)
        elif ev == "CANDIDATE_INVALIDATED":
            invalidated.append({"stage": stg, "reason": e.get("reason", "stale")})
            if stg:
                stages[stg] = {**(stages.get(stg) or {}), "status": "stale"}
        elif ev == "RELEASE_VALIDATED" and stg:
            stages[stg] = {**(stages.get(stg) or {}), "status": "passed", "report": e.get("artifact")}
            _stamp(stg, cid)
        elif ev == "CANDIDATE_PROMOTED":
            # Prefer the event's own id; fall back to active, then to the last candidate id
            # seen anywhere in the journal (handles promotion events emitted without the id).
            accepted_candidate = cid or active_candidate or last_seen_candidate
            # A promotion makes the promoted candidate the ACTIVE candidate too — repairing a
            # stale active id left over from a prior round (HV-MIRROR-01).
            if accepted_candidate:
                active_candidate = accepted_candidate
                _stamp("release", accepted_candidate)
            # Do not regress a flow that already reached HANDED_OFF (a repair/late promotion
            # event that re-affirms the accepted id must not downgrade the terminal status).
            if status != "HANDED_OFF":
                status = "RELEASED"
        elif ev == "HANDOFF_WRITTEN":
            if cid:
                accepted_candidate = cid
                active_candidate = cid
            elif accepted_candidate is None:
                accepted_candidate = active_candidate or last_seen_candidate
            _stamp("release", accepted_candidate)
            status = "HANDED_OFF"

    # design_iteration_count preference order (mirrors architecture_event_journal):
    #   1. explicit iteration bumps (none in the RTL event vocabulary today → 0),
    #   2. FINDING_ROUTED design-fix routes (each routed finding is a design-fix iteration),
    #   3. max(0, #CANDIDATE_INTEGRATED - 1) — oldest fallback (first integration is not a re-iter).
    # iteration_count_authoritative is True ONLY when the journal carries an EXACT durable signal
    # (DESIGN_ITERATION_BUMPED). RTL emits none today, so the count here is a best-effort proxy for
    # full-scratch recovery — resync_from_journal must NOT clobber a coordinator-owned count with it
    # (that would DESYNC from the manifest authority, e.g. proxy 18 vs manifest 7).
    if iteration_bumps > 0:
        design_iter = iteration_bumps
        iter_authoritative = True
    elif design_fix_routes > 0:
        design_iter = design_fix_routes
        iter_authoritative = False
    else:
        design_iter = max(0, integrated_count - 1)
        iter_authoritative = False
    return {
        "flow_id": flow_id, "status": status,
        "active_rtl_candidate_id": active_candidate,
        "accepted_rtl_candidate_id": accepted_candidate,
        "design_iteration_count": design_iter,
        "iteration_count_authoritative": iter_authoritative,
        "stages": stages, "invalidated": invalidated,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL flow event journal append/verify/tail.")
    ap.add_argument("--events", required=True, help="path to events.jsonl")
    ap.add_argument("--flow-id", default=None)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_ap = sub.add_parser("append", help="append one event (schema-validated)")
    p_ap.add_argument("--event", required=True)
    p_ap.add_argument("--stage", default=None)
    p_ap.add_argument("--rtl-candidate-id", default=None)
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
                     rtl_candidate_id=args.rtl_candidate_id,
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
