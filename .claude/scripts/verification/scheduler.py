#!/home/s8/Babel/.venv/bin/python
"""scheduler.py — compute the runnable set from the verification dependency graph (§14.1).

Pure function + CLI. It NEVER spawns anything — the coordinator reads this schedule and
decides what to launch (refactor plan §9.3). Given the flow state (stage statuses from
state.py) plus the compiled plan/work-packages, it answers: which stages/packages are
runnable NOW, which are blocked and why, and what the intended parallelism groups are.

Dependency graph (refactor plan §14.1):

    preflight
      -> contract ---> test-author[package 1..N] -> dynamic jobs -> dynamic fan-in
           |                                              |
           +----------------> formal partitions -> formal fan-in
      -> env ------------------------------------------- (feeds ALL execution stages)
                                                        -> coverage audit
                                                        -> release audit

Rules encoded here:
  - contract and env are both gated only on PREFLIGHTED and run in PARALLEL (§14.1);
  - test-author packages require contract AND env passed; each package is an independent
    parallel unit (disjoint write scope, §10.3) EXCEPT frozen packages (change_authority
    =frozen) which are never authored — they are read-only black boxes (§16.4);
  - dynamic requires all in-scope test-author packages passed + env; formal requires
    contract + env (it does not wait on dynamic);
  - coverage requires BOTH dynamic AND formal terminal (per profile) — §14.1;
  - release is last: requires coverage passed (§14.1/§10.7).

Concurrency + per-tool license semaphores are emitted as intended parallelism groups
(§14.3): the scheduler declares the groups; the coordinator/resource-lock enforce them.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

# stage -> stages that must be "passed" before it can run (§14.1).
STAGE_DEPS = {
    "contract": [],          # gated on flow PREFLIGHTED, not on another stage
    "env": [],               # parallel with contract
    "test_package": ["contract", "env"],
    "dynamic": ["test_package", "env"],
    "formal": ["contract", "env"],
    "coverage": ["dynamic", "formal"],
    "release": ["coverage"],
}

# Intended parallelism groups (§14.3): stages within a group may run concurrently; each
# EDA backend holds its own license semaphore so the coordinator serializes within a class.
PARALLEL_GROUPS = [
    ["contract", "env"],                 # only after PREFLIGHTED
    ["test_package", "formal"],          # authoring packages || formal partitions
    ["dynamic"],                         # dynamic jobs (fan-out inside is job-level)
    ["coverage"],
    ["release"],
]

# Per-tool license semaphores the coordinator must respect (conceptual; enforced by the
# resource lock). Emitted so the schedule is explicit about contention.
LICENSE_SEMAPHORES = {
    "dynamic": "xcelium_slot",
    "formal": "jasper_slot",
    "coverage": "imc_or_verilator_slot",
}

TERMINAL_PASS = {"passed"}
TERMINAL_ANY = {"passed", "failed", "blocked", "cancelled", "tool_error"}


def _stage_status(state: dict, stage: str) -> str:
    return (state.get("stages", {}).get(stage) or {}).get("status", "not_run")


def compute_schedule(state: dict, plan: dict | None, work_packages: dict | None) -> dict:
    """Return {runnable, blocked, parallel_groups, packages, flow_status}. Pure; no I/O."""
    flow_status = state.get("status", "NEW")
    preflighted = flow_status not in ("NEW",)  # any state past NEW implies preflight ran

    # Whether the active profile requires formal (JasperGold must-prove). When it does NOT,
    # the `formal` stage is not scheduled and `coverage` must not wait on it — otherwise a
    # no-formal profile (e.g. legacy-strict) blocks coverage → release forever. fanin.py
    # auto-passes the formal dimension in that case, so the two must agree here.
    profile = ((plan or {}).get("profile") or state.get("profile") or {})
    formal_required = profile.get("formal_required") is True

    # Effective per-stage dependency graph, specialized by the profile.
    stage_deps = {s: list(d) for s, d in STAGE_DEPS.items()}
    if not formal_required:
        stage_deps["coverage"] = [d for d in stage_deps["coverage"] if d != "formal"]

    runnable: list[dict] = []
    blocked: list[dict] = []

    # Package inventory: authorable packages are editable ones; frozen packages are recorded
    # but never scheduled for authoring (read-only black boxes, §16.4).
    pkgs = ((work_packages or {}).get("packages")
            or (plan or {}).get("work_packages") or [])
    authorable = [p for p in pkgs if p.get("change_authority") != "frozen"]
    frozen = [p for p in pkgs if p.get("change_authority") == "frozen"]

    for stage, deps in stage_deps.items():
        # A no-formal profile does not schedule the formal stage at all.
        if stage == "formal" and not formal_required:
            continue
        cur = _stage_status(state, stage)
        if cur in TERMINAL_PASS:
            continue  # already done
        if cur == "running":
            blocked.append({"stage": stage, "reason": "ALREADY_RUNNING"})
            continue

        # preflight gate on the two entry stages
        if stage in ("contract", "env") and not preflighted:
            blocked.append({"stage": stage, "reason": "NOT_PREFLIGHTED"})
            continue

        unmet = [d for d in deps if _stage_status(state, d) not in TERMINAL_PASS]
        if unmet:
            blocked.append({"stage": stage, "reason": "UNMET_DEPS", "waiting_on": unmet,
                            "dep_status": {d: _stage_status(state, d) for d in deps}})
            continue

        entry = {"stage": stage}
        if stage in LICENSE_SEMAPHORES:
            entry["license_semaphore"] = LICENSE_SEMAPHORES[stage]
        if stage == "test_package":
            # one runnable unit per editable package (parallel, disjoint write scope)
            entry["packages"] = [p.get("package_id") for p in authorable]
            entry["parallel"] = True
        runnable.append(entry)

    # A plan that declares required tests but yields an empty authorable set is a contract
    # failure, not an empty happy pass (§14.2). Surface it.
    if plan is not None and not authorable and (plan.get("test_scenarios") or plan.get("requirements")):
        blocked.append({"stage": "test_package", "reason": "NO_AUTHORABLE_PACKAGES_BUT_PLAN_REQUIRES_TESTS"})

    return {
        "valid": True,
        "flow_status": flow_status,
        "runnable": runnable,
        "blocked": blocked,
        "parallel_groups": PARALLEL_GROUPS,
        "license_semaphores": LICENSE_SEMAPHORES,
        "packages": {
            "authorable": [p.get("package_id") for p in authorable],
            "frozen_readonly": [p.get("package_id") for p in frozen],
        },
    }


def _load_json(path: str | None) -> dict | None:
    if not path:
        return None
    return json.loads(Path(path).read_text())


def main() -> int:
    ap = argparse.ArgumentParser(description="Compute the runnable verification set (§14.1). Pure — no spawning.")
    ap.add_argument("--state", required=True, help="path to verification_flow_state.json")
    ap.add_argument("--plan", default=None, help="path to compiled verification_plan.json")
    ap.add_argument("--work-packages", default=None, help="path to verification_work_packages.json")
    args = ap.parse_args()

    try:
        state = _load_json(args.state)
    except (json.JSONDecodeError, OSError) as e:
        print(json.dumps({"valid": False, "error": f"STATE_UNPARSEABLE: {e}"}))
        return 1
    if state is None:
        print(json.dumps({"valid": False, "error": f"STATE_NOT_FOUND: {args.state}"}))
        return 1
    try:
        plan = _load_json(args.plan)
        wp = _load_json(args.work_packages)
    except (json.JSONDecodeError, OSError) as e:
        print(json.dumps({"valid": False, "error": f"PLAN_OR_WP_UNPARSEABLE: {e}"}))
        return 1

    result = compute_schedule(state, plan, wp)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
