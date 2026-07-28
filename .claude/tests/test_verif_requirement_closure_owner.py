#!/home/s8/Babel/.venv/bin/python
"""O7 / V-02 — requirement_closure owner-boundary guard is non-vacuous.

Two defects were recorded in verif_audit_findings_2026-07-14 item 2:

  (a) the owner-boundary guard was VACUOUS. It asserted `reviewed is True` for a closed
      non-dynamic requirement — but _check_monotone already forces every earlier gate
      (including `reviewed`) true whenever `closed` is true, so the assertion could never
      fire. A dynamic regression pass could therefore auto-close an architecture/review
      requirement with no external evidence at all.
  (b) _NON_DYNAMIC_OWNERS was missing dft / ppa / pkg / kpi (plan §5.11/§5.12), so those
      four owners were not protected by the boundary at all.

The fix makes the guard depend on a real artifact (a non-empty evidence_ids list) and
extends the owner set. These tests pin BOTH halves and are mutation-verified:

  * revert the owner set to {"architecture","review"} -> the dft/ppa/pkg/kpi cases FAIL.
  * revert the guard to the `reviewed` bit                -> the no-evidence cases FAIL.
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / ".claude" / "scripts" / "verification"))

from requirement_closure import _NON_DYNAMIC_OWNERS, evaluate  # noqa: E402

_results: list[tuple[str, bool, str]] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name,
                           (" :: " + detail) if detail and not ok else ""))


# every gate true == a fully closed record (monotonicity satisfied)
_ALL_GATES = {
    "mapped": True, "implemented": True, "verification_asset_implemented": True,
    "executed": True, "passed_or_proven": True, "coverage_observed": True,
    "reviewed": True, "closed": True,
}


def _rec(rid: str, owner: str, *, evidence: list[str] | None = None) -> dict:
    r = dict(_ALL_GATES)
    r["req_id"] = rid
    r["owner"] = owner
    if evidence is not None:
        r["evidence_ids"] = evidence
    return r


def _violation_for(rid: str, out: dict) -> bool:
    return any(rid in v for v in out["violations"])


def test_owner_set_covers_all_six() -> None:
    """(b) dft/ppa/pkg/kpi must be in the protected set alongside architecture/review."""
    for owner in ("architecture", "review", "dft", "ppa", "pkg", "kpi"):
        _check(f"ownerset.{owner}_protected", owner in _NON_DYNAMIC_OWNERS,
               f"{owner} missing from _NON_DYNAMIC_OWNERS")


def test_closed_non_dynamic_without_evidence_violates() -> None:
    """(a) the load-bearing case: fully-monotone closed record, non-dynamic owner, NO
    evidence_ids -> MUST be a violation. Under the old `reviewed`-bit guard this passed
    silently, because monotonicity had already forced reviewed=true."""
    for owner in ("architecture", "review", "dft", "ppa", "pkg", "kpi"):
        out = evaluate([_rec(f"SYS-{owner}", owner, evidence=[])])
        _check(f"noevidence.{owner}_violates",
               _violation_for(f"SYS-{owner}", out) and out["valid"] is False,
               f"owner={owner} closed with empty evidence_ids was accepted: {out['violations']}")


def test_missing_evidence_key_also_violates() -> None:
    """An absent evidence_ids key is the same fail-closed case as an empty list."""
    out = evaluate([_rec("SYS-NOKEY", "dft")])  # no evidence_ids at all
    _check("noevidence.absent_key_violates",
           _violation_for("SYS-NOKEY", out) and out["valid"] is False,
           f"absent evidence_ids accepted: {out['violations']}")


def test_closed_non_dynamic_with_evidence_is_clean() -> None:
    """The guard must not over-block: real external evidence closes it legitimately."""
    out = evaluate([_rec("SYS-OK", "architecture", evidence=["ARCH-EV-1"])])
    _check("evidence.present_is_clean",
           not _violation_for("SYS-OK", out) and out["valid"] is True,
           f"evidence-backed closure was rejected: {out['violations']}")


def test_dynamic_owner_needs_no_evidence_ids() -> None:
    """A dynamic-owned requirement is closable on the regression pass itself — the boundary
    must NOT demand evidence_ids there (that would be a false block)."""
    out = evaluate([_rec("SYS-DYN", "verification", evidence=[])])
    _check("dynamic.owner_not_constrained",
           not _violation_for("SYS-DYN", out) and out["valid"] is True,
           f"dynamic owner was wrongly constrained: {out['violations']}")


def test_owner_resolved_from_plan_when_absent_on_record() -> None:
    """owner may come from the compiled plan (plan_owners) rather than the record; the
    boundary must apply either way, else a record that simply omits `owner` escapes."""
    rec = dict(_ALL_GATES)
    rec["req_id"] = "SYS-PLAN"
    rec["evidence_ids"] = []
    out = evaluate([rec], plan_owners={"SYS-PLAN": "kpi"})
    _check("planowner.boundary_applies",
           _violation_for("SYS-PLAN", out) and out["valid"] is False,
           f"plan-supplied owner escaped the boundary: {out['violations']}")


def test_monotonicity_still_enforced() -> None:
    """Regression guard: the owner fix must not have disturbed the monotonicity check."""
    rec = dict(_ALL_GATES)
    rec["req_id"] = "SYS-MONO"
    rec["owner"] = "architecture"
    rec["evidence_ids"] = ["EV"]
    rec["coverage_observed"] = False          # closed=true but an earlier gate false
    out = evaluate([rec])
    _check("monotone.still_enforced",
           _violation_for("SYS-MONO", out) and out["valid"] is False,
           "non-monotone record was accepted")


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true")
    ap.add_argument("test", nargs="?")
    a = ap.parse_args()
    names = sorted(n for n in globals() if n.startswith("test_"))
    if a.list:
        for n in names:
            print(n)
        raise SystemExit(0)
    for name in ([a.test] if a.test else names):
        globals()[name]()
    failed = [t[0] for t in _results if not t[1]]
    print("\n%d/%d requirement-closure owner-boundary checks PASS"
          % (len(_results) - len(failed), len(_results)))
    if failed:
        print("FAILED: " + ", ".join(failed))
        raise SystemExit(1)
