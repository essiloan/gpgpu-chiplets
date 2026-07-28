#!/home/s8/Babel/.venv/bin/python
"""rtl_state.py — atomic RTL flow-state machine writer/reader.

`designs/<name>/rtl/rtl_flow_state.json` is the mutable snapshot of one bba-guru-rtl
run. It is the ONLY file agents read to learn "what stage, what candidate, what's
stale". It is written ONLY here (atomic: fcntl.flock + fsync + os.replace) —
agents/hooks never Edit it directly. The append-only events.jsonl (rtl_event_journal)
is the durable truth; this snapshot is rebuilt from it.

Location parallels designs/<name>/synthesis/synthesis_flow_state.json and
designs/<name>/pd/pd_flow_state.json so the fan-in/lesson hooks discover it without
resolving a run_tag.

Identity keys: design_iteration_count (a new candidate from a review/static change
request; only the coordinator increments) + active/accepted rtl_candidate_id (the
immutable integrated-source candidate evaluators consume). Mirrors synth_state.py.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import tempfile
from pathlib import Path

STATE_FILENAME = "rtl_flow_state.json"
SCHEMA_NAME = "rtl_flow_state.schema.json"

# Stage FSM. contract freezes the source-set/ownership/profile contract;
# implementation + integration produce the candidate lineage; static + review are the
# evaluators; release aggregates + promotes.
STAGES = ["contract", "implementation", "integration", "static", "review", "release"]
# Read-only evaluators — marked stale when a new candidate is integrated.
EVALUATORS = ["static", "review"]

_STAGE_TRANSITIONS = {
    s: {"pending": {"passed", "failed", "blocked", "partial"},
        "passed":  {"stale", "passed"},
        "partial": {"passed", "failed", "stale"},
        "stale":   {"passed", "failed"},
        "failed":  {"passed", "blocked", "partial"},
        "blocked": {"passed", "failed"}}
    for s in STAGES
}

# Which stages each changed-input invalidates (conservative fail-safe).
INVALIDATION_MAP = {
    "mas_set": ["contract", "implementation", "integration", "static", "review", "release"],
    "ownership_manifest": ["contract", "implementation", "integration", "static", "review", "release"],
    "profile": ["static", "review", "release"],
    "rtl_source": ["integration", "static", "review", "release"],
    "work_package": ["implementation", "integration", "static", "review", "release"],
    "cbb_binding": ["integration", "static", "review", "release"],
}


def _harness_root() -> Path:
    """Locate HARNESS_ROOT (the dir holding .claude/) via parents[], like the
    reference scripts. Falls back to CWD if not found."""
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / SCHEMA_NAME).is_file():
            return anc
    return Path.cwd()


def _schema_path() -> Path:
    return _harness_root() / ".claude" / "schemas" / SCHEMA_NAME


def _validate(state: dict) -> None:
    """Validate against rtl_flow_state.schema.json. Fail-closed: raise on any error."""
    sp = _schema_path()
    if not sp.is_file():
        raise SystemExit(f"schema not found: {sp}")
    import jsonschema
    schema = json.loads(sp.read_text())
    jsonschema.Draft7Validator(schema).validate(state)


def _lock_path(state_path: Path) -> Path:
    return state_path.with_suffix(state_path.suffix + ".lock")


def _atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    lock = _lock_path(path)
    with open(lock, "w") as lf:
        fcntl.flock(lf.fileno(), fcntl.LOCK_EX)
        fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=path.name + ".", suffix=".tmp")
        try:
            with os.fdopen(fd, "w") as f:
                f.write(text)
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, path)
        finally:
            try:
                if os.path.exists(tmp):
                    os.unlink(tmp)
            except OSError:
                pass


def default_profiles() -> dict:
    return {"syntax_style": "required", "compile_elab": "required",
            "superlint": "structural", "cdc_intent": "inventory",
            "release_claim": "structural-lint"}


def empty_state(flow_id: str, design_name: str, events_path: str,
                profiles: dict | None = None) -> dict:
    return {
        "schema_version": "1.0",
        "flow_id": flow_id,
        "design_name": design_name,
        "run_tag": None,
        "profiles": profiles or default_profiles(),
        "status": "NEW",
        "active_rtl_candidate_id": None,
        "accepted_rtl_candidate_id": None,
        "design_iteration_count": 0,
        "design_iteration_limit": 3,
        "global_feedback_count": 0,
        "tool_retries": {s: 0 for s in STAGES},
        "stages": {s: {"status": "pending"} for s in STAGES},
        "invalidated": [],
        "capability_manifest": None,
        "work_packages": [],
        "event_journal": events_path,
        "last_updated": None,
    }


def load(state_path: str | Path) -> dict | None:
    p = Path(state_path)
    if not p.is_file():
        return None
    return json.loads(p.read_text())


def validate_transition(stage: str, cur_status: str, new_status: str) -> bool:
    return new_status in _STAGE_TRANSITIONS.get(stage, {}).get(cur_status, set())


def set_stage(state: dict, stage: str, new_status: str, *,
              rtl_candidate_id: str | None = None, work_package_id: str | None = None,
              report: str | None = None) -> None:
    """Update one stage's status with FSM validation. Raises on an illegal transition."""
    if stage not in STAGES:
        raise ValueError(f"unknown rtl stage: {stage!r}")
    cur = state.get("stages", {}).get(stage, {"status": "pending"})
    cur_status = cur.get("status", "pending")
    if not validate_transition(stage, cur_status, new_status):
        raise ValueError(f"illegal rtl state transition: {stage} {cur_status!r} -> {new_status!r}")
    cur = dict(cur)
    cur["status"] = new_status
    if rtl_candidate_id is not None:
        cur["rtl_candidate_id"] = rtl_candidate_id
    if work_package_id is not None:
        cur["work_package_id"] = work_package_id
    if report is not None:
        cur["report"] = report
    state.setdefault("stages", {})[stage] = cur


def attach_report(state: dict, stage: str, report: str) -> None:
    """Attach a stage report pointer without changing status."""
    if stage not in STAGES:
        raise ValueError(f"unknown rtl stage: {stage!r}")
    cur = dict(state.get("stages", {}).get(stage, {"status": "pending"}))
    cur["report"] = report
    state.setdefault("stages", {})[stage] = cur


def record_tool_retry(state: dict, stage: str) -> int:
    """Increment the per-stage same-input tool/setup/parser retry counter. These do NOT
    consume the design-iteration budget."""
    if stage not in STAGES:
        raise ValueError(f"unknown rtl stage: {stage!r}")
    tr = state.setdefault("tool_retries", {s: 0 for s in STAGES})
    tr[stage] = int(tr.get(stage, 0)) + 1
    return tr[stage]


def bump_design_iteration(state: dict, reason: str, *,
                          rtl_candidate_id: str | None = None) -> int:
    """The coordinator integrated a new candidate from a review/static change request.
    Bumps design_iteration_count, marks every read-only evaluator STALE, records the
    invalidation. Returns the new iteration count. Only the coordinator calls this."""
    state["design_iteration_count"] = int(state.get("design_iteration_count", 0)) + 1
    new_iter = state["design_iteration_count"]
    if rtl_candidate_id:
        state["active_rtl_candidate_id"] = rtl_candidate_id
    for s in EVALUATORS + ["release"]:
        st = state.get("stages", {}).get(s, {"status": "pending"})
        if st.get("status") == "passed":
            try:
                set_stage(state, s, "stale")
            except ValueError:
                pass
            state.setdefault("invalidated", []).append(
                {"stage": s, "design_iteration": new_iter - 1, "reason": reason})
    return new_iter


def invalidate_for_change(state: dict, changed_input: str, reason: str) -> list[str]:
    """Apply an invalidation: mark the mapped stages stale + record it. Returns the
    invalidated stage list. Unknown changed_input → no-op (conservative fail-safe)."""
    stages = INVALIDATION_MAP.get(changed_input, [])
    out = []
    for s in stages:
        st = state.get("stages", {}).get(s, {"status": "pending"})
        if st.get("status") == "passed":
            try:
                set_stage(state, s, "stale")
            except ValueError:
                continue
            state.setdefault("invalidated", []).append(
                {"stage": s, "changed_input": changed_input, "reason": reason})
            out.append(s)
    return out


def record_release(state: dict, rtl_candidate_id: str) -> None:
    """Record a release promotion into the flow-state snapshot: pin the accepted candidate
    and set status RELEASED. Pure state mutation — the CLI verb emits the durable
    CANDIDATE_PROMOTED journal event (carrying the id) alongside this, so a rebuild can
    recover accepted_rtl_candidate_id even if a caller emitted a bare event without the id.
    Mirrors architecture_state.record_release (RTL has no separate release-id to mint).

    ATOMIC MIRROR UPDATE (HV-MIRROR-01, 2026-07-23): a promotion pins accepted_rtl_candidate_id
    AND re-points active_rtl_candidate_id AND the release-stage rtl_candidate_id mirror to the
    promoted id. The historic bug (fixed here) set active ONLY when it was None, so a stale
    'RTL-C-xxxx-pending' left over from a prior round survived promotion and desynced the mirror
    from the durable journal (RTLDEF-VER-010). The promoted candidate is, by definition, the one
    under evaluation at promotion — active must equal accepted after a release. The durable
    events.jsonl remains the source of truth; `resync-from-journal` can always rebuild this."""
    state["accepted_rtl_candidate_id"] = rtl_candidate_id
    # A promotion makes the promoted candidate BOTH the accepted and the active candidate.
    # Unconditional (not only-when-None): the whole point is to overwrite a stale active id.
    state["active_rtl_candidate_id"] = rtl_candidate_id
    # Re-point the release-stage candidate mirror so no stale per-stage id survives promotion.
    rel = dict(state.get("stages", {}).get("release", {"status": "pending"}))
    rel["rtl_candidate_id"] = rtl_candidate_id
    state.setdefault("stages", {})["release"] = rel
    # Do not regress a flow that already reached HANDED_OFF.
    if state.get("status") != "HANDED_OFF":
        state["status"] = "RELEASED"


def resync_from_journal(state: dict, snapshot: dict) -> dict:
    """Reconcile the mutable snapshot to a journal-derived snapshot (the documented recovery
    path). Overlays ONLY journal-authoritative identity/status fields onto the full state,
    preserving run-local detail the journal does not carry (profiles, limits, tool_retries,
    work_packages, capability_manifest). Also re-points each stage's rtl_candidate_id mirror
    from the journal so no stale per-stage id survives. Returns a `changed` diff (was/now per
    field) for auditability. Never hand-edits JSON — callers reach this via the CLI verb, which
    appends NO events (the journal stays authoritative).

    HV-MIRROR-01: this is the RTL twin of architecture_state resync-from-journal."""
    changed: dict = {}
    for k in ("status", "active_rtl_candidate_id", "accepted_rtl_candidate_id"):
        if k in snapshot and state.get(k) != snapshot[k]:
            changed[k] = {"was": state.get(k), "now": snapshot[k]}
            state[k] = snapshot[k]
    # design_iteration_count is COORDINATOR-owned (bump-iteration), not derivable from the RTL
    # journal today (no DESIGN_ITERATION_BUMPED events). Only overlay it when the journal carries
    # an AUTHORITATIVE signal; otherwise preserve the coordinator/manifest value. Overwriting it
    # with the FINDING_ROUTED proxy would itself create a desync (proxy 18 vs manifest 7).
    if snapshot.get("iteration_count_authoritative") is True:
        k = "design_iteration_count"
        if k in snapshot and state.get(k) != snapshot[k]:
            changed[k] = {"was": state.get(k), "now": snapshot[k]}
            state[k] = snapshot[k]
    # Re-point per-stage rtl_candidate_id mirrors from the journal-derived stages{} view.
    jstages = snapshot.get("stages", {}) or {}
    for s, jst in jstages.items():
        if s not in STAGES:
            continue
        jcid = jst.get("rtl_candidate_id")
        if jcid is None:
            continue
        cur = dict(state.get("stages", {}).get(s, {"status": "pending"}))
        if cur.get("rtl_candidate_id") != jcid:
            changed.setdefault("stages", {})[s] = {
                "was": cur.get("rtl_candidate_id"), "now": jcid}
            cur["rtl_candidate_id"] = jcid
            state.setdefault("stages", {})[s] = cur
    return changed


def save(state_path: str | Path, state: dict) -> None:
    from datetime import datetime, timezone
    state["last_updated"] = datetime.now(timezone.utc).isoformat()
    _validate(state)
    _atomic_write(Path(state_path), json.dumps(state, indent=2, ensure_ascii=False))


def state_path_for(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "rtl" / STATE_FILENAME


def events_path_for(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "rtl" / "events.jsonl"


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL flow state atomic writer/reader.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", default=None)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_init = sub.add_parser("init", help="create the flow state (no-op if it exists)")
    p_init.add_argument("--force", action="store_true", help="overwrite an existing state")

    sub.add_parser("get", help="print the current state")

    p_ss = sub.add_parser("set-stage", help="set a stage status with FSM validation")
    p_ss.add_argument("--stage", required=True, choices=STAGES)
    p_ss.add_argument("--status", required=True)
    p_ss.add_argument("--rtl-candidate-id", default=None)
    p_ss.add_argument("--work-package-id", default=None)
    p_ss.add_argument("--report", default=None)

    p_st = sub.add_parser("set-status", help="set the top-level flow status")
    p_st.add_argument("--status", required=True)

    p_inv = sub.add_parser("invalidate", help="mark stages stale for a changed input")
    p_inv.add_argument("--changed-input", required=True,
                       help=f"one of {sorted(INVALIDATION_MAP)}")
    p_inv.add_argument("--reason", default="change")

    p_bump = sub.add_parser("bump-iteration", help="coordinator: seal a new design iteration")
    p_bump.add_argument("--reason", default="design-fix")
    p_bump.add_argument("--rtl-candidate-id", default=None)

    p_tr = sub.add_parser("record-tool-retry", help="increment a per-stage tool retry counter")
    p_tr.add_argument("--stage", required=True, choices=STAGES)

    p_ar = sub.add_parser("attach-report", help="attach a stage report pointer")
    p_ar.add_argument("--stage", required=True, choices=STAGES)
    p_ar.add_argument("--report", required=True)

    p_rel = sub.add_parser("record-release",
                           help="record a release promotion (set accepted_rtl_candidate_id + "
                                "status RELEASED) and emit the durable CANDIDATE_PROMOTED event")
    p_rel.add_argument("--rtl-candidate-id", required=True, help="the promoted RTL-Cxxxx")

    sub.add_parser("resync-from-journal",
                   help="reconcile the snapshot to the durable events.jsonl (the documented "
                        "recovery path): overlay journal-derived status/candidate/iteration "
                        "fields + per-stage candidate mirrors onto the full state and re-save "
                        "(schema-validated). Appends no events; the journal stays authoritative.")

    args = ap.parse_args()
    sp = state_path_for(args.root, args.design)
    ep = events_path_for(args.root, args.design)
    state = load(sp)

    if args.cmd == "init":
        if state is not None and not getattr(args, "force", False):
            print(json.dumps({"valid": True, "action": "init", "note": "already exists",
                              "path": str(sp)}))
            return 0
        state = empty_state(args.flow_id or f"RTL-{args.design}", args.design, str(ep))
        save(sp, state)
        print(json.dumps({"valid": True, "action": "init", "path": str(sp)}))
        return 0

    if state is None:
        print(json.dumps({"valid": False, "error": "no state; run `init` first"}))
        return 1

    if args.cmd == "get":
        print(json.dumps(state, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "set-stage":
        try:
            set_stage(state, args.stage, args.status,
                      rtl_candidate_id=args.rtl_candidate_id,
                      work_package_id=args.work_package_id, report=args.report)
        except ValueError as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        save(sp, state)
        print(json.dumps({"valid": True, "action": "set_stage", "stage": args.stage,
                          "status": args.status}))
        return 0

    if args.cmd == "set-status":
        state["status"] = args.status
        try:
            save(sp, state)
        except Exception as e:  # noqa: BLE001 — schema enum violation surfaces here
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        print(json.dumps({"valid": True, "action": "set_status", "status": args.status}))
        return 0

    if args.cmd == "invalidate":
        inv = invalidate_for_change(state, args.changed_input, args.reason)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "invalidate", "stages": inv}))
        return 0

    if args.cmd == "bump-iteration":
        n = bump_design_iteration(state, args.reason, rtl_candidate_id=args.rtl_candidate_id)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "bump_iteration",
                          "design_iteration_count": n}))
        return 0

    if args.cmd == "record-tool-retry":
        n = record_tool_retry(state, args.stage)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "record_tool_retry",
                          "stage": args.stage, "count": n}))
        return 0

    if args.cmd == "attach-report":
        try:
            attach_report(state, args.stage, args.report)
        except ValueError as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        save(sp, state)
        print(json.dumps({"valid": True, "action": "attach_report", "stage": args.stage}))
        return 0

    if args.cmd == "record-release":
        record_release(state, args.rtl_candidate_id)
        try:
            save(sp, state)
        except Exception as e:  # noqa: BLE001 — surface schema violation
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        # Emit the durable CANDIDATE_PROMOTED event carrying the id, so a journal rebuild
        # recovers accepted_rtl_candidate_id without trusting this mutable snapshot.
        import importlib
        journal = importlib.import_module("rtl_event_journal")
        journal.append(str(ep), state["flow_id"], "CANDIDATE_PROMOTED",
                       stage="release", rtl_candidate_id=args.rtl_candidate_id)
        print(json.dumps({"valid": True, "action": "record_release",
                          "accepted_rtl_candidate_id": args.rtl_candidate_id}))
        return 0

    if args.cmd == "resync-from-journal":
        import importlib
        journal = importlib.import_module("rtl_event_journal")
        try:
            snap = journal.rebuild_state_snapshot(str(ep))
        except ValueError as e:  # broken/tampered chain — never overwrite from a bad journal
            print(json.dumps({"valid": False, "error": f"journal unusable: {e}"}))
            return 1
        changed = resync_from_journal(state, snap)
        try:
            save(sp, state)
        except Exception as e:  # noqa: BLE001 — surface schema violation
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        print(json.dumps({"valid": True, "action": "resync_from_journal",
                          "changed": changed}, ensure_ascii=False))
        return 0

    print(json.dumps(state, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
