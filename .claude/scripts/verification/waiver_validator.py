#!/home/s8/Babel/.venv/bin/python
"""waiver_validator.py — external waiver ledger validator (self-authorization FORBIDDEN).

bba-guru-verification refactor plan §5.6 (the current `{"coverage_waiver":{"authorized":true}}`
self-grant is unacceptable), §11.6 (exclusion vs waiver are SEPARATE), §23.9 (a report's own
boolean field can NEVER authorize a waiver). The audit reproduced NEG-001: a producer added
`authorized:true` to its own report and passed the whole coverage gate.

A waiver is valid ONLY when it is ledger-backed and carries every non-self-grantable field:
  - waiver_id            external ledger id (e.g. VRF-WVR-0007)
  - approver             a distinct named authority — never the report author
  - approved_at          when it was granted
  - expires_at           time-boxed; a past expiry does NOT relax anything
  - scope.candidate_id   bound to ONE verif_candidate_id — never silently applies to another
  - scope.metric_ids     the explicit metrics it covers
  - status == approved   expired/revoked never relax a gate

`self_authorization_forbidden` is a const-true invariant: this validator has NO code path that
lets a value inside the report being gated grant its own waiver. Exclusion (kind=exclusion,
design-intent unreachable, applied pre-review to the denominator) is kept SEPARATE from a
waiver (kind=coverage-waiver, accepted debt, post-review, time-boxed).

CLI validates a candidate's waiver set against a candidate_id + the metrics needing relief:
Output {valid, active_waivers, rejected, exclusions, covered_metrics, reasons, summary}.
"""
from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

# Invariant surfaced in output — matches verification_profile.waiver_policy.
SELF_AUTHORIZATION_FORBIDDEN = True

_REQUIRED = ("waiver_id", "kind", "scope", "reason", "approver", "approved_at", "status")


def _parse_ts(s):
    if not isinstance(s, str) or not s.strip():
        return None
    txt = s.strip().replace("Z", "+00:00")
    try:
        dt = datetime.fromisoformat(txt)
    except ValueError:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


def _is_expired(expires_at, now: datetime) -> bool:
    """A null/absent expiry is treated as EXPIRED (fail-closed: a waiver must be time-boxed)."""
    exp = _parse_ts(expires_at)
    if exp is None:
        return True
    return exp <= now


def validate_waivers(ledger: dict, candidate_id: str,
                     now: datetime | None = None) -> dict:
    """Validate every waiver in an external ledger for one candidate.

    Rejects a waiver that: is missing a required field, is self-authored (approver blank),
    is not status=approved, is expired/not-time-boxed, or is scoped to another candidate."""
    now = now or datetime.now(timezone.utc)
    reasons: list[str] = []
    active_waivers: list[dict] = []
    rejected: list[dict] = []
    exclusions: list[dict] = []
    covered_metrics: set[str] = set()

    waivers = ledger.get("waivers", []) if isinstance(ledger, dict) else []

    for w in waivers:
        wid = w.get("waiver_id", "<no-id>")

        def reject(reason):
            rejected.append({"waiver_id": wid, "reason": reason})
            reasons.append(f"{wid}: {reason}")

        # 1. shape — every non-self-grantable field must be present
        missing = [f for f in _REQUIRED if not w.get(f)]
        if missing:
            reject(f"missing required field(s): {missing}")
            continue
        scope = w.get("scope") or {}
        if not scope.get("candidate_id") or not isinstance(scope.get("metric_ids"), list):
            reject("scope must name candidate_id + metric_ids (explicit scope required)")
            continue

        # 2. approver must be a distinct named authority (self-authorization forbidden).
        #    We cannot know the report author's name here, but a blank/placeholder approver
        #    is rejected; the ledger being an EXTERNAL file is the structural separation.
        approver = str(w.get("approver", "")).strip()
        if not approver or approver.lower() in ("self", "report", "author", "n/a", "none"):
            reject("approver missing or self-referential — self-authorization forbidden")
            continue

        # 3. kind: exclusion is separate from coverage-waiver
        kind = w.get("kind")

        # 4. status must be approved
        if w.get("status") != "approved":
            reject(f"status={w.get('status')} (only 'approved' relaxes a gate)")
            continue

        # 5. must be scoped to THIS candidate
        if scope.get("candidate_id") != candidate_id:
            reject(f"scope.candidate_id={scope.get('candidate_id')} != active candidate {candidate_id}")
            continue

        # 6. time-boxed and not past (exclusions are pre-review design-intent and need not
        #    expire; coverage-waivers MUST be time-boxed).
        if kind == "coverage-waiver" and _is_expired(w.get("expires_at"), now):
            reject(f"expired or not time-boxed (expires_at={w.get('expires_at')})")
            continue

        # accepted
        if kind == "exclusion":
            exclusions.append(w)
        else:
            active_waivers.append(w)
        for mid in scope.get("metric_ids", []):
            covered_metrics.add(mid)

    valid = len(rejected) == 0

    return {
        "valid": valid,
        "self_authorization_forbidden": SELF_AUTHORIZATION_FORBIDDEN,
        "candidate_id": candidate_id,
        "active_waivers": [w["waiver_id"] for w in active_waivers],
        "exclusions": [w["waiver_id"] for w in exclusions],
        "covered_metrics": sorted(covered_metrics),
        "rejected": rejected,
        "reasons": reasons,
        "summary": f"{len(active_waivers)} active waiver(s), {len(exclusions)} exclusion(s), "
                   f"{len(rejected)} rejected for candidate {candidate_id}",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="External waiver ledger validator (self-authorization forbidden).")
    ap.add_argument("--ledger-json", required=True, help="verification_waiver_ledger.json")
    ap.add_argument("--candidate-id", required=True, help="active verif_candidate_id")
    ap.add_argument("--now", default=None, help="ISO timestamp override (for deterministic tests)")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    ledger = json.loads(Path(args.ledger_json).read_text())
    now = _parse_ts(args.now) if args.now else None
    r = validate_waivers(ledger, args.candidate_id, now)
    print(json.dumps(r, indent=2 if args.pretty else None))
    return 0 if r["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
