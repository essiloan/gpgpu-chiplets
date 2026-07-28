#!/home/s8/Babel/.venv/bin/python
"""pd_flow_state.py — atomic PD flow-state machine writer/reader.

`designs/<name>/pd/pd_flow_state.json` is the mutable snapshot of one PD run. It is the
ONLY file agents read to learn "what stage, what physical_revision, what's stale". It is
written ONLY here — agents/hooks never Edit it directly (refactor plan §9.3/§4.15).

Atomicity (extends adaptive/adaptive_init.py:53-57 temp+os.replace with flock+fsync):
write to a sibling temp file -> fsync -> os.replace (atomic on POSIX). fcntl.flock guards
against concurrent writers (e.g. two workers racing the same flow). State transitions are
validated against a small FSM so a corrupt/out-of-order update fails closed.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import tempfile
from pathlib import Path

STATE_FILENAME = "pd_flow_state.json"

# Finite state machine: which stage statuses each PD stage may move to.
# (Floorplan/implementation mutate; extraction/timing/power/physverify/lec are read-only
# closure owners; release aggregates. See plan §10.1.)
_STAGE_TRANSITIONS = {
    "floorplan":     {"pending": {"passed", "failed", "blocked"},
                      "passed":  {"stale", "passed"},
                      "stale":   {"passed", "failed"},
                      "failed":  {"passed", "blocked"},
                      "blocked": {"passed", "failed"}},
    "implementation":{"pending": {"passed", "failed", "blocked"},
                      "passed":  {"stale", "passed"},
                      "stale":   {"passed", "failed"},
                      "failed":  {"passed", "blocked"},
                      "blocked": {"passed", "failed"}},
    # read-only closure owners: once passed at a revision, a new revision marks them stale.
    "extraction":    {"pending": {"passed", "failed", "blocked"}, "passed": {"stale", "passed"}, "stale": {"passed", "failed"}, "failed": {"passed", "blocked"}, "blocked": {"passed", "failed"}},
    "timing":        {"pending": {"passed", "failed", "blocked"}, "passed": {"stale", "passed"}, "stale": {"passed", "failed"}, "failed": {"passed", "blocked"}, "blocked": {"passed", "failed"}},
    "power":         {"pending": {"passed", "failed", "blocked"}, "passed": {"stale", "passed"}, "stale": {"passed", "failed"}, "failed": {"passed", "blocked"}, "blocked": {"passed", "failed"}},
    "physverify":    {"pending": {"passed", "failed", "blocked"}, "passed": {"stale", "passed"}, "stale": {"passed", "failed"}, "failed": {"passed", "blocked"}, "blocked": {"passed", "failed"}},
    "lec":           {"pending": {"passed", "failed", "blocked"}, "passed": {"stale", "passed"}, "stale": {"passed", "failed"}, "failed": {"passed", "blocked"}, "blocked": {"passed", "failed"}},
    "release":       {"pending": {"passed", "failed", "blocked"}, "passed": {"passed"}, "failed": {"passed", "blocked"}, "blocked": {"passed", "failed"}},
}
STAGES = list(_STAGE_TRANSITIONS)


def _lock_path(state_path: Path) -> Path:
    return state_path.with_suffix(state_path.suffix + ".lock")


def _atomic_write(path: Path, text: str) -> None:
    """fsync'd temp + os.replace, guarded by fcntl.flock."""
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


def empty_state(flow_id: str, design_name: str) -> dict:
    return {
        "flow_id": flow_id,
        "design_name": design_name,
        "status": "running",
        "active_floorplan_revision": 0,
        "active_physical_revision": 0,
        "physical_iteration_count": 0,
        "stages": {s: {"status": "pending"} for s in STAGES},
        "invalidated": [],
        "open_change_requests": [],
    }


def load(state_path: str | Path) -> dict | None:
    p = Path(state_path)
    if not p.is_file():
        return None
    return json.loads(p.read_text())


def validate_transition(stage: str, cur_status: str, new_status: str) -> bool:
    allowed = _STAGE_TRANSITIONS.get(stage, {}).get(cur_status, set())
    return new_status in allowed


def set_stage(state: dict, stage: str, new_status: str, *,
              physical_revision: int | None = None, report: str | None = None,
              revision: int | None = None, parasitic_set_id: str | None = None) -> None:
    """Update one stage's status with FSM validation. Raises on an illegal transition so
    a corrupt/coordinator-bug update fails closed instead of silently masking state."""
    cur = state.get("stages", {}).get(stage, {"status": "pending"})
    cur_status = cur.get("status", "pending")
    if not validate_transition(stage, cur_status, new_status):
        raise ValueError(f"illegal PD state transition: {stage} {cur_status!r} -> {new_status!r}")
    cur = dict(cur)
    cur["status"] = new_status
    if physical_revision is not None:
        cur["physical_revision"] = physical_revision
    if revision is not None:  # floorplan revision
        cur["revision"] = revision
    if parasitic_set_id is not None:
        cur["parasitic_set_id"] = parasitic_set_id
    if report:
        cur["report"] = report
    state.setdefault("stages", {})[stage] = cur


def bump_physical_revision(state: dict, reason: str) -> int:
    """A mutating owner (floorplan/implementation) changed the DB/DEF/netlist/PG/fill.
    Bumps the revision, marks every read-only closure stage STALE, and records the
    invalidation. Returns the new revision number."""
    state["active_physical_revision"] = int(state.get("active_physical_revision", 0)) + 1
    state["physical_iteration_count"] = int(state.get("physical_iteration_count", 0)) + 1
    new_rev = state["active_physical_revision"]
    read_only = ["extraction", "timing", "power", "physverify", "lec", "release"]
    for s in read_only:
        st = state.get("stages", {}).get(s, {"status": "pending"})
        if st.get("status") == "passed":
            try:
                set_stage(state, s, "stale")
            except ValueError:
                pass
            state.setdefault("invalidated", []).append(
                {"stage": s, "physical_revision": st.get("physical_revision", new_rev - 1), "reason": reason})
    return new_rev


def save(state_path: str | Path, state: dict) -> None:
    _atomic_write(Path(state_path), json.dumps(state, indent=2, ensure_ascii=False))


def state_path_for(root: str | Path, design: str) -> Path:
    return Path(root) / "designs" / design / "pd" / STATE_FILENAME


def main() -> int:
    ap = argparse.ArgumentParser(description="PD flow state atomic writer/reader.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--init", action="store_true", help="create an empty state if absent")
    ap.add_argument("--show", action="store_true", help="print the current state and exit")
    ap.add_argument("--set-stage", default=None, help="stage name to update")
    ap.add_argument("--status", default=None, help="new status for --set-stage")
    ap.add_argument("--physical-revision", type=int, default=None)
    ap.add_argument("--revision", type=int, default=None, help="floorplan revision (Fn)")
    ap.add_argument("--report", default=None)
    ap.add_argument("--bump", action="store_true", help="bump physical_revision (invalidates read-only stages)")
    ap.add_argument("--bump-reason", default="physical change")
    args = ap.parse_args()
    sp = state_path_for(args.root, args.design)
    state = load(sp)
    if state is None:
        if not (args.init or args.flow_id):
            print(json.dumps({"valid": False, "error": "no state; pass --init or --flow-id"}))
            return 1
        state = empty_state(args.flow_id or f"pd-{args.design}", args.design)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "init", "path": str(sp)}))
        return 0
    if args.show:
        print(json.dumps(state, indent=2)); return 0
    if args.bump:
        new_rev = bump_physical_revision(state, args.bump_reason)
        save(sp, state)
        print(json.dumps({"valid": True, "action": "bump", "active_physical_revision": new_rev}))
        return 0
    if args.set_stage and args.status:
        try:
            set_stage(state, args.set_stage, args.status,
                      physical_revision=args.physical_revision, revision=args.revision,
                      report=args.report)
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
