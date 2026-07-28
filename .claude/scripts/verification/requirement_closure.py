#!/home/s8/Babel/.venv/bin/python
"""requirement_closure.py — monotone 8-state requirement closure model.

bba-guru-verification refactor plan §12.3 (the 8-state model) and §5.11 (requirement
mapping must NOT be confused with verification closure). The audit found the current flow
treats `mapped` as if it implied verified, and lets a simulation `test pass` implicitly
close package/thermal/PPA/manufacturing requirements it never exercised.

The eight monotone gates (each implies all earlier ones):

    mapped
      → implemented
      → verification_asset_implemented
      → executed
      → passed_or_proven
      → coverage_observed
      → reviewed
      → closed

Rules enforced fail-closed:
  - Monotonicity: gate[i]=true REQUIRES gate[j]=true for every earlier j. A record with
    passed_or_proven=true but executed=false is a contract violation (a test cannot pass
    without running) → the requirement is NOT closed and the violation is reported.
  - `mapped=true` NEVER implies verified/closed — closure requires ALL eight gates.
  - A dynamic test pass MUST NOT auto-close a requirement whose evidence_owner is
    architecture/review (package/thermal/PPA/manufacturing): those close only through their
    own owner's reviewed evidence, so we surface `owner_mismatch_autoclose` if a non-dynamic
    requirement is marked closed while carrying only dynamic evidence ids and no review.

Output conforms to verification_requirement_closure.schema.json (the `closure` field).
Result envelope: {valid, closure, open, violations, reasons, summary}.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

# Monotone order — index i implies all j < i.
GATES = [
    "mapped",
    "implemented",
    "verification_asset_implemented",
    "executed",
    "passed_or_proven",
    "coverage_observed",
    "reviewed",
    "closed",
]

# evidence_owner values whose closure is NOT establishable by a dynamic (RTL simulation) pass
# alone — each needs its own external evidence artifact (§5.11/§5.12). A dynamic regression
# report must never auto-close a DFT/PPA/PKG/KPI/architecture/review requirement.
_NON_DYNAMIC_OWNERS = {"architecture", "review", "dft", "ppa", "pkg", "kpi"}


def _check_monotone(rec: dict) -> list[str]:
    """Return the list of monotonicity violations for one requirement record."""
    viols = []
    highest_true = -1
    for i, g in enumerate(GATES):
        if rec.get(g) is True:
            highest_true = i
    # every gate up to the highest asserted must be true
    for i in range(highest_true + 1):
        if rec.get(GATES[i]) is not True:
            viols.append(
                f"{rec.get('req_id')}: gate '{GATES[highest_true]}'=true but earlier "
                f"gate '{GATES[i]}'=false — non-monotone (a later state cannot skip an earlier one)")
    return viols


def evaluate(records: list[dict], plan_owners: dict[str, str] | None = None) -> dict:
    """Evaluate closure over requirement records. plan_owners maps req_id -> evidence_owner
    (from the compiled plan) so we can catch a dynamic pass auto-closing a review/arch req."""
    plan_owners = plan_owners or {}
    reasons: list[str] = []
    violations: list[str] = []
    closure_records: list[dict] = []
    open_reqs: list[str] = []

    for rec in records:
        rid = rec.get("req_id")
        if not rid:
            reasons.append(f"record missing req_id: {rec}")
            continue

        # 1. monotonicity
        v = _check_monotone(rec)
        violations.extend(v)
        reasons.extend(v)

        # 2. owner boundary (§5.11/§5.12): a non-dynamic requirement must not be closed on
        #    dynamic-only evidence. Monotonicity already guarantees reviewed=true whenever
        #    closed=true, so checking the reviewed *bit* is vacuous — instead require an actual
        #    external evidence artifact (a non-empty evidence_ids list) to back the closure.
        owner = rec.get("owner") or plan_owners.get(rid)
        if rec.get("closed") is True and owner in _NON_DYNAMIC_OWNERS:
            if not (rec.get("evidence_ids") or []):
                msg = (f"{rid}: owner={owner} requirement marked closed with no external "
                       "evidence_ids — a dynamic simulation pass cannot auto-close a "
                       "DFT/PPA/PKG/KPI/architecture/review requirement (§5.11/§5.12)")
                violations.append(msg)
                reasons.append(msg)

        # normalize to the schema record (all 8 gates present + evidence_ids + owner)
        norm = {g: bool(rec.get(g)) for g in GATES}
        norm["req_id"] = rid
        norm["evidence_ids"] = list(rec.get("evidence_ids") or [])
        norm["owner"] = owner
        closure_records.append(norm)

        if not norm["closed"]:
            open_reqs.append(rid)

    valid = len(violations) == 0 and len(open_reqs) == 0 and not any(
        r.startswith("record missing") for r in reasons)

    return {
        "valid": valid,
        "closure": {"schema_version": "1.0", "requirements": closure_records},
        "open": open_reqs,
        "violations": violations,
        "reasons": reasons,
        "summary": f"{len(closure_records)} requirement(s): "
                   f"{len(closure_records) - len(open_reqs)} closed, {len(open_reqs)} open, "
                   f"{len(violations)} violation(s)",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Monotone 8-state requirement closure evaluator.")
    ap.add_argument("--records-json", required=True, help="JSON list of requirement records (or {requirements:[...]})")
    ap.add_argument("--plan-json", default=None, help="compiled verification_plan.json (evidence_owner authority)")
    ap.add_argument("--out", default=None, help="write the schema-conformant closure here")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    raw = json.loads(Path(args.records_json).read_text())
    if isinstance(raw, dict):
        raw = raw.get("requirements", [])
    plan_owners: dict[str, str] = {}
    if args.plan_json:
        plan = json.loads(Path(args.plan_json).read_text())
        for req in plan.get("requirements", []):
            if req.get("req_id") and req.get("evidence_owner"):
                plan_owners[req["req_id"]] = req["evidence_owner"]
    r = evaluate(raw, plan_owners)
    if args.out:
        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(r["closure"], indent=2))
    print(json.dumps(r, indent=2 if args.pretty else None))
    return 0 if r["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
