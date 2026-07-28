#!/home/s8/Babel/.venv/bin/python
"""synth_state.py — atomic synthesis flow-state machine writer/reader.

`designs/<name>/synthesis/synthesis_flow_state.json` is the mutable snapshot of one
synthesis run. It is the ONLY file agents read to learn "what stage, what candidate,
what's stale". It is written ONLY here (atomic: fcntl.flock + fsync + os.replace) —
agents/hooks never Edit it directly (refactor plan §11.2/§11.3). The append-only
events.jsonl is the durable truth; this snapshot is rebuilt from it.

LOCATION DECISION (documented deviation from refactor plan §10.2): the plan places the
flow state under designs/<name>/runs/<run_tag>/synthesis/. We place it under
designs/<name>/synthesis/ instead — parallel to designs/<name>/pd/pd_flow_state.json —
so the fan-in/lesson hooks can discover it without resolving a run_tag. Canonical
outputs (netlist.v/SDF/SDC/synth_report.json/ready-for-pd.md) are still promoted to the
stable paths in §10.1.

Identity keys differ from PD's physical_revision model: synthesis uses
design_iteration_count (new candidate with a different strategy/input vector) +
logic_candidate_id (immutable Genus output) + release_candidate_id (what evaluators
consume). Invalidation rules follow refactor plan §11.4.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import tempfile
from pathlib import Path

STATE_FILENAME = "synthesis_flow_state.json"

# Stage FSM. constraints/cdc/implementation/dft mutate (produce the candidate lineage);
# equivalence/timing/power are read-only evaluators; release aggregates.
STAGES = ["constraints", "cdc", "implementation", "dft", "equivalence", "timing", "power", "release"]
EVALUATORS = ["equivalence", "timing", "power"]  # read-only; marked stale on a new candidate/constraint

_STAGE_TRANSITIONS = {
    s: {"pending": {"passed", "failed", "blocked", "partial"},
        "passed":  {"stale", "passed"},
        "partial": {"passed", "failed", "stale"},
        "stale":   {"passed", "failed"},
        "failed":  {"passed", "blocked", "partial"},
        "blocked": {"passed", "failed"}}
    for s in STAGES
}

# Refactor plan §11.4: which stages each changed-input invalidates.
INVALIDATION_MAP = {
    "mas_clock_reset_target": ["constraints", "cdc", "implementation", "dft", "release"],
    "rtl": ["cdc", "implementation", "dft", "equivalence", "timing", "power", "release"],
    "sdc_constraint": ["implementation", "dft", "equivalence", "timing", "power", "release"],
    "library_lef_macro": ["implementation", "equivalence", "timing", "power", "release"],
    "genus_strategy": ["implementation", "dft", "equivalence", "timing", "power", "release"],
    "dft_profile_output_netlist": ["equivalence", "timing", "power", "release"],
    "required_view_profile": ["timing", "release"],
    "activity_set": ["power", "release"],
    "power_intent": ["power", "release"],
    "scope_budget": ["power", "release"],
}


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
    return {"functional": "research-functional", "timing": "synth-tt-setup-hold",
            "power": "vectorless-estimate", "low_power": "clock-gating-only",
            "dft": "architecture-readiness", "release_claim": "ready-for-pd-research"}


def empty_state(flow_id: str, design_name: str, profiles: dict | None = None) -> dict:
    return {
        "schema_version": "1.0",
        "flow_id": flow_id,
        "design_name": design_name,
        "profiles": profiles or default_profiles(),
        "status": "INIT",
        "constraint_revision": None,
        "active_logic_candidate_id": None,
        "active_release_candidate_id": None,
        "accepted_release_candidate_id": None,
        "design_iteration_count": 0,
        "design_iteration_limit": 6,
        "global_feedback_count": 0,
        "tool_retries": {s: 0 for s in STAGES},
        "stages": {s: {"status": "pending"} for s in STAGES},
        "invalidated": [],
        "event_journal": None,
        "capability_manifest": None,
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
              logic_candidate_id: str | None = None, release_candidate_id: str | None = None,
              constraint_revision: str | None = None, report: str | None = None) -> None:
    """Update one stage's status with FSM validation. Raises on an illegal transition."""
    cur = state.get("stages", {}).get(stage, {"status": "pending"})
    cur_status = cur.get("status", "pending")
    if not validate_transition(stage, cur_status, new_status):
        raise ValueError(f"illegal synthesis state transition: {stage} {cur_status!r} -> {new_status!r}")
    cur = dict(cur)
    cur["status"] = new_status
    if logic_candidate_id is not None:
        cur["logic_candidate_id"] = logic_candidate_id
    if release_candidate_id is not None:
        cur["release_candidate_id"] = release_candidate_id
    if constraint_revision is not None:
        cur["constraint_revision"] = constraint_revision
    if report:
        cur["report"] = report
    state.setdefault("stages", {})[stage] = cur


def bump_design_iteration(state: dict, reason: str, *, logic_candidate_id: str | None = None,
                          release_candidate_id: str | None = None) -> int:
    """The coordinator sealed a new candidate with a different strategy/input vector.
    Bumps design_iteration_count, marks every read-only evaluator STALE, and records the
    invalidation. Returns the new iteration count. Only the coordinator calls this."""
    state["design_iteration_count"] = int(state.get("design_iteration_count", 0)) + 1
    new_iter = state["design_iteration_count"]
    if logic_candidate_id:
        state["active_logic_candidate_id"] = logic_candidate_id
    if release_candidate_id:
        state["active_release_candidate_id"] = release_candidate_id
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
    """Apply a §11.4 invalidation: mark the mapped stages stale + record it. Returns the
    invalidated stage list. Unknown changed_input → no-op (fail-safe, not fail-closed:
    invalidation is conservative, never silently accepts stale evidence)."""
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


def save(state_path: str | Path, state: dict) -> None:
    from datetime import datetime, timezone
    state["last_updated"] = datetime.now(timezone.utc).isoformat()
    _atomic_write(Path(state_path), json.dumps(state, indent=2, ensure_ascii=False))


def state_path_for(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "synthesis" / STATE_FILENAME


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis flow state atomic writer/reader.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--init", action="store_true")
    ap.add_argument("--show", action="store_true")
    ap.add_argument("--set-stage", default=None)
    ap.add_argument("--status", default=None)
    ap.add_argument("--logic-candidate-id", default=None)
    ap.add_argument("--release-candidate-id", default=None)
    ap.add_argument("--constraint-revision", default=None)
    ap.add_argument("--report", default=None)
    ap.add_argument("--bump-iteration", action="store_true")
    ap.add_argument("--invalidate-for", default=None, help=f"changed_input key: {sorted(INVALIDATION_MAP)}")
    ap.add_argument("--reason", default="change")
    args = ap.parse_args()
    sp = state_path_for(args.root, args.design)
    state = load(sp)
    if state is None:
        if not (args.init or args.flow_id):
            print(json.dumps({"valid": False, "error": "no state; pass --init or --flow-id"}))
            return 1
        state = empty_state(args.flow_id or f"SYN-{args.design}", args.design)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "init", "path": str(sp)}))
        return 0
    if args.show:
        print(json.dumps(state, indent=2)); return 0
    if args.bump_iteration:
        n = bump_design_iteration(state, args.reason, logic_candidate_id=args.logic_candidate_id,
                                  release_candidate_id=args.release_candidate_id)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "bump_iteration", "design_iteration_count": n}))
        return 0
    if args.invalidate_for:
        inv = invalidate_for_change(state, args.invalidate_for, args.reason)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "invalidate", "stages": inv}))
        return 0
    if args.set_stage and args.status:
        try:
            set_stage(state, args.set_stage, args.status,
                      logic_candidate_id=args.logic_candidate_id,
                      release_candidate_id=args.release_candidate_id,
                      constraint_revision=args.constraint_revision, report=args.report)
        except ValueError as e:
            print(json.dumps({"valid": False, "error": str(e)}))
            return 1
        save(sp, state)
        print(json.dumps({"valid": True, "action": "set_stage", "stage": args.set_stage, "status": args.status}))
        return 0
    print(json.dumps(state, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
