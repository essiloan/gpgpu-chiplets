#!/home/s8/Babel/.venv/bin/python
"""architecture_state.py — atomic architecture flow-state machine writer/reader.

`designs/<name>/architecture/architecture_flow_state.json` is the mutable snapshot of one
bba-architect run. It is the ONLY file agents read to learn "what stage, what candidate,
what's stale". It is written ONLY here (atomic: fcntl.flock + fsync + os.replace) —
agents/hooks never Edit it directly. The append-only events.jsonl
(architecture_event_journal) is the durable truth; this snapshot is rebuilt from it.

Location parallels designs/<name>/rtl/rtl_flow_state.json and
designs/<name>/synthesis/synthesis_flow_state.json so the fan-in/lesson hooks discover it
without resolving a run_tag.

Identity keys: design_iteration_count (a new candidate from a review/static change
request; only the coordinator increments) + active/accepted architecture_candidate_id (the
immutable integrated-contract candidate evaluators consume). Mirrors rtl_state.py with the
plan §6.1 architecture FSM and the richer user-gate lifecycle.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import tempfile
from pathlib import Path

STATE_FILENAME = "architecture_flow_state.json"
SCHEMA_NAME = "architecture_flow_state.schema.json"

# Stage FSM. contract freezes the idea/authority/work-package contract; prd/system/module
# produce the candidate lineage; integration seals it; static + review are the evaluators;
# release aggregates + promotes.
STAGES = ["contract", "prd", "system", "module", "integration", "static", "review", "release"]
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

# Which stages each changed-input invalidates (conservative fail-safe). Keys mirror
# architecture_change_impact.changed_input. An unknown key invalidates nothing.
INVALIDATION_MAP = {
    "idea_set": STAGES[:],
    "prd_set": ["prd", "system", "module", "integration", "static", "review", "release"],
    "arch_spec_set": ["system", "module", "integration", "static", "review", "release"],
    "authority_registry": ["system", "module", "integration", "static", "review", "release"],
    "requirement_set": ["prd", "system", "module", "integration", "static", "review", "release"],
    "module_contract": ["module", "integration", "static", "review", "release"],
    "connection_graph": ["integration", "static", "review", "release"],
    "acir": ["integration", "static", "review", "release"],
    "retrieval_manifest": ["static", "review", "release"],
    "profile": ["static", "review", "release"],
    "work_package": ["prd", "system", "module", "integration", "static", "review", "release"],
}


def _harness_root() -> Path:
    """Locate HARNESS_ROOT (the dir holding .claude/) via parents[], like the reference
    scripts. Falls back to CWD if not found."""
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / SCHEMA_NAME).is_file():
            return anc
    return Path.cwd()


def _schema_path() -> Path:
    return _harness_root() / ".claude" / "schemas" / SCHEMA_NAME


def _validate(state: dict) -> None:
    """Validate against architecture_flow_state.schema.json. Fail-closed: raise on error."""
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
    return {"prd_depth": "standard", "authority_strictness": "strict",
            "acir_coverage": "partial", "review_lanes": [],
            "release_claim": "structural"}


def empty_state(flow_id: str, design_name: str, events_path: str,
                profiles: "dict | None" = None) -> dict:
    return {
        "schema_version": "1.0",
        "flow_id": flow_id,
        "design_name": design_name,
        "run_tag": None,
        "profiles": profiles or default_profiles(),
        "status": "NEW",
        "active_architecture_candidate_id": None,
        "accepted_architecture_candidate_id": None,
        "accepted_release_id": None,
        "released_at": None,
        "design_iteration_count": 0,
        "design_iteration_limit": 3,
        "global_feedback_count": 0,
        "global_feedback_limit": 10,
        "tool_retries": {s: 0 for s in STAGES},
        "stages": {s: {"status": "pending"} for s in STAGES},
        "user_gates": [],
        "invalidated": [],
        "capability_manifest": None,
        "work_packages": [],
        "event_journal": events_path,
        "last_updated": None,
    }


def load(state_path: "str | Path") -> "dict | None":
    p = Path(state_path)
    if not p.is_file():
        return None
    return json.loads(p.read_text())


def validate_transition(stage: str, cur_status: str, new_status: str) -> bool:
    return new_status in _STAGE_TRANSITIONS.get(stage, {}).get(cur_status, set())


def set_stage(state: dict, stage: str, new_status: str, *,
              architecture_candidate_id: "str | None" = None,
              work_package_id: "str | None" = None,
              report: "str | None" = None) -> None:
    """Update one stage's status with FSM validation. Raises on an illegal transition."""
    if stage not in STAGES:
        raise ValueError(f"unknown architecture stage: {stage!r}")
    cur = state.get("stages", {}).get(stage, {"status": "pending"})
    cur_status = cur.get("status", "pending")
    if not validate_transition(stage, cur_status, new_status):
        raise ValueError(f"illegal architecture state transition: {stage} {cur_status!r} -> {new_status!r}")
    cur = dict(cur)
    cur["status"] = new_status
    if architecture_candidate_id is not None:
        cur["architecture_candidate_id"] = architecture_candidate_id
    if work_package_id is not None:
        cur["work_package_id"] = work_package_id
    if report is not None:
        cur["report"] = report
    state.setdefault("stages", {})[stage] = cur


def attach_report(state: dict, stage: str, report: str) -> None:
    """Attach a stage report pointer without changing status."""
    if stage not in STAGES:
        raise ValueError(f"unknown architecture stage: {stage!r}")
    cur = dict(state.get("stages", {}).get(stage, {"status": "pending"}))
    cur["report"] = report
    state.setdefault("stages", {})[stage] = cur


def record_tool_retry(state: dict, stage: str) -> int:
    """Increment the per-stage same-input tool/setup/parser retry counter. These do NOT
    consume the design-iteration budget (plan §6.3)."""
    if stage not in STAGES:
        raise ValueError(f"unknown architecture stage: {stage!r}")
    tr = state.setdefault("tool_retries", {s: 0 for s in STAGES})
    tr[stage] = int(tr.get(stage, 0)) + 1
    return tr[stage]


def bump_design_iteration(state: dict, reason: str, *,
                          architecture_candidate_id: "str | None" = None) -> int:
    """The coordinator integrated a new candidate from a review/static change request.
    Bumps design_iteration_count, marks every read-only evaluator STALE, records the
    invalidation. Returns the new iteration count. Only the coordinator calls this."""
    state["design_iteration_count"] = int(state.get("design_iteration_count", 0)) + 1
    new_iter = state["design_iteration_count"]
    if architecture_candidate_id:
        state["active_architecture_candidate_id"] = architecture_candidate_id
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


def invalidate_for_change(state: dict, changed_input: str, reason: str) -> "list[str]":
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


def record_user_gate(state: dict, gate_record: dict) -> None:
    """Upsert a durable user-gate record into user_gates[] by decision_id (plan §6.2).
    The coordinator never relies on session memory for a gate decision."""
    did = gate_record.get("decision_id")
    gates = state.setdefault("user_gates", [])
    for i, g in enumerate(gates):
        if g.get("decision_id") == did:
            gates[i] = gate_record
            return
    gates.append(gate_record)


def record_release(state: dict, release_id: str,
                   architecture_candidate_id: "str | None" = None,
                   released_at: "str | None" = None) -> None:
    """Record a release promotion into the flow-state snapshot (mirrors the RELEASE_PROMOTED
    journal event). Sets accepted_release_id + released_at, and pins the accepted candidate
    that the release promoted. Pure state mutation — the CLI verb appends the durable
    RELEASE_PROMOTED journal event alongside this so a rebuild can recover it."""
    from datetime import datetime, timezone
    state["accepted_release_id"] = release_id
    state["released_at"] = released_at or datetime.now(timezone.utc).isoformat()
    if architecture_candidate_id:
        state["accepted_architecture_candidate_id"] = architecture_candidate_id
        if state.get("active_architecture_candidate_id") is None:
            state["active_architecture_candidate_id"] = architecture_candidate_id


def save(state_path: "str | Path", state: dict) -> None:
    from datetime import datetime, timezone
    state["last_updated"] = datetime.now(timezone.utc).isoformat()
    _validate(state)
    _atomic_write(Path(state_path), json.dumps(state, indent=2, ensure_ascii=False))


def state_path_for(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / STATE_FILENAME


def events_path_for(root: "str | Path", design: str) -> Path:
    return Path(root) / "designs" / design / "architecture" / "events.jsonl"


def compute_change_impact(state: dict, changed_input: str, design: str,
                          reason: "str | None" = None) -> dict:
    """Project the invalidation of `changed_input` into an architecture_change_impact record
    (plan §11.2 / Phase-2 stale dependency graph) WITHOUT mutating state. Package-level
    invalidation reads work_packages[].invalidation_deps."""
    from datetime import datetime, timezone
    stages = INVALIDATION_MAP.get(changed_input, [])
    inval_pkgs = []
    for wp in state.get("work_packages", []) or []:
        deps = wp.get("invalidation_deps") or []
        if changed_input in deps:
            pid = wp.get("package_id")
            if pid:
                inval_pkgs.append(pid)
    return {
        "schema_version": "1.0",
        "design_name": design,
        "changed_input": changed_input,
        "reason": reason,
        "invalidated_stages": stages,
        "invalidated_packages": sorted(inval_pkgs),
        "prior_candidate_id": state.get("active_architecture_candidate_id"),
        "computed_at": datetime.now(timezone.utc).isoformat(),
    }


def _validate_change_impact(rec: dict) -> None:
    import jsonschema
    sp = _harness_root() / ".claude" / "schemas" / "architecture_change_impact.schema.json"
    if sp.is_file():
        jsonschema.Draft7Validator(json.loads(sp.read_text())).validate(rec)


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture flow state atomic writer/reader.")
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
    p_ss.add_argument("--architecture-candidate-id", default=None)
    p_ss.add_argument("--work-package-id", default=None)
    p_ss.add_argument("--report", default=None)

    p_st = sub.add_parser("set-status", help="set the top-level flow status")
    p_st.add_argument("--status", required=True)

    p_inv = sub.add_parser("invalidate", help="mark stages stale for a changed input")
    p_inv.add_argument("--changed-input", required=True,
                       help=f"one of {sorted(INVALIDATION_MAP)}")
    p_inv.add_argument("--reason", default="change")

    p_ci = sub.add_parser("change-impact",
                          help="compute an architecture_change_impact record (no state mutation)")
    p_ci.add_argument("--changed-input", required=True, help=f"one of {sorted(INVALIDATION_MAP)}")
    p_ci.add_argument("--reason", default=None)
    p_ci.add_argument("--out", default=None)

    p_bump = sub.add_parser("bump-iteration", help="coordinator: seal a new design iteration")
    p_bump.add_argument("--reason", default="design-fix")
    p_bump.add_argument("--architecture-candidate-id", default=None)

    p_tr = sub.add_parser("record-tool-retry", help="increment a per-stage tool retry counter")
    p_tr.add_argument("--stage", required=True, choices=STAGES)

    p_ar = sub.add_parser("attach-report", help="attach a stage report pointer")
    p_ar.add_argument("--stage", required=True, choices=STAGES)
    p_ar.add_argument("--report", required=True)

    p_ug = sub.add_parser("record-user-gate", help="upsert a durable user-gate record")
    p_ug.add_argument("--gate-json", required=True, help="path to the architecture_user_gate record")

    p_rel = sub.add_parser("record-release",
                           help="record a release promotion (accepted_release_id + released_at) "
                                "and append the durable RELEASE_PROMOTED journal event")
    p_rel.add_argument("--release-id", required=True, help="ARCH-Rxxxx minted at promotion")
    p_rel.add_argument("--architecture-candidate-id", default=None,
                       help="the accepted ARCH-Cxxxx this release promoted")
    p_rel.add_argument("--released-at", default=None,
                       help="ISO-8601 UTC timestamp; defaults to now")

    sub.add_parser("resync-from-journal",
                   help="reconcile the snapshot to the durable events.jsonl (the documented "
                        "recovery path): overlay journal-derived status/candidate/release/"
                        "iteration fields onto the full state and re-save (schema-validated). "
                        "Appends no events; the journal stays the source of truth.")

    args = ap.parse_args()
    sp = state_path_for(args.root, args.design)
    ep = events_path_for(args.root, args.design)
    state = load(sp)

    if args.cmd == "init":
        if state is not None and not getattr(args, "force", False):
            print(json.dumps({"valid": True, "action": "init", "note": "already exists",
                              "path": str(sp)}))
            return 0
        state = empty_state(args.flow_id or f"ARCH-{args.design}", args.design, str(ep))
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
                      architecture_candidate_id=args.architecture_candidate_id,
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

    if args.cmd == "change-impact":
        rec = compute_change_impact(state, args.changed_input, args.design, args.reason)
        _validate_change_impact(rec)
        if args.out:
            outp = Path(args.out)
            outp.parent.mkdir(parents=True, exist_ok=True)
            outp.write_text(json.dumps(rec, indent=2, ensure_ascii=False))
            rec["_written_to"] = str(outp)
        print(json.dumps(rec, indent=2, ensure_ascii=False))
        return 0

    if args.cmd == "bump-iteration":
        n = bump_design_iteration(state, args.reason,
                                  architecture_candidate_id=args.architecture_candidate_id)
        save(sp, state)
        # Emit the durable iteration event so a journal rebuild recovers the exact count
        # (not a proxy). reason carries the fix trigger; attempt carries the new count.
        import importlib
        journal = importlib.import_module("architecture_event_journal")
        journal.append(str(ep), state["flow_id"], "DESIGN_ITERATION_BUMPED",
                       stage="integration",
                       architecture_candidate_id=args.architecture_candidate_id,
                       attempt=n, reason=args.reason)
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

    if args.cmd == "record-user-gate":
        try:
            gate_record = json.loads(Path(args.gate_json).read_text())
        except (json.JSONDecodeError, OSError) as e:
            print(json.dumps({"valid": False, "error": f"gate json unreadable: {e}"}))
            return 1
        record_user_gate(state, gate_record)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "record_user_gate",
                          "decision_id": gate_record.get("decision_id")}))
        return 0

    if args.cmd == "record-release":
        record_release(state, args.release_id,
                       architecture_candidate_id=args.architecture_candidate_id,
                       released_at=args.released_at)
        try:
            save(sp, state)
        except Exception as e:  # noqa: BLE001 — surface schema violation instead of aborting
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        # Append the durable RELEASE_PROMOTED event so a journal rebuild can recover
        # accepted_release_id without trusting this mutable snapshot.
        import importlib
        journal = importlib.import_module("architecture_event_journal")
        journal.append(str(ep), state["flow_id"], "RELEASE_PROMOTED", stage="release",
                       architecture_candidate_id=state.get("accepted_architecture_candidate_id"),
                       release_id=args.release_id)
        print(json.dumps({"valid": True, "action": "record_release",
                          "accepted_release_id": args.release_id,
                          "accepted_architecture_candidate_id":
                              state.get("accepted_architecture_candidate_id")}))
        return 0

    if args.cmd == "resync-from-journal":
        import importlib
        journal = importlib.import_module("architecture_event_journal")
        try:
            snap = journal.rebuild_state_snapshot(str(ep))
        except ValueError as e:  # broken/tampered chain — never overwrite from a bad journal
            print(json.dumps({"valid": False, "error": f"journal unusable: {e}"}))
            return 1
        # Overlay only the journal-authoritative fields onto the full state; keep run-local
        # detail the journal does not carry (profiles, limits, tool_retries, work_packages,
        # full user-gate question bodies).
        changed = {}
        for k in ("status", "active_architecture_candidate_id",
                  "accepted_architecture_candidate_id", "accepted_release_id",
                  "released_at", "design_iteration_count"):
            if k in snap and state.get(k) != snap[k]:
                changed[k] = {"was": state.get(k), "now": snap[k]}
                state[k] = snap[k]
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
