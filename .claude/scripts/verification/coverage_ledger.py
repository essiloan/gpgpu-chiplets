#!/home/s8/Babel/.venv/bin/python
"""coverage_ledger.py — per-metric coverage ledger + profile comparison (NO cross-backend merge).

bba-guru-verification refactor plan §5.9 (denominator/backend/scope missing today) and §11.5
(coverage is four layers, a percentage is only a derived metric). The audit found the same
"90%" could come from completely different scopes/backends and still be gated identically.

This script builds a `verification_metric_ledger.schema.json`-conformant ledger where every
row = {metric_id, kind, backend, tool_version, scope, covered, total, excluded,
effective_total, value_pct(derived), database_digest, exclusion_ids, status}. Rules it
enforces fail-closed:

  - ONE backend per metric. A Verilator toggle number and an Xcelium toggle number are NEVER
    averaged into one percentage (§5.11/§11.5). If the same metric_id is presented under two
    different backends we do NOT merge — we flag a cross_backend_conflict and fail. metric_id
    is expected to encode its own scope, so the join key is (metric_id, backend).
  - effective_total = total - excluded; value_pct is measured against effective_total.
  - Unknown stays null. A metric whose covered/total is unknown is NOT fabricated to 0/100 —
    it is held out of the schema-conformant ledger (which requires a numeric value_pct) and
    reported in `unknown_metrics`, and it makes the run non-clean. Never 0, never 100.
  - status ∈ {met, below_target, excluded}: compared against the profile coverage_targets for
    the metric's kind. A kind with no profile target is ungated (status=met, note recorded).

Output: {valid, ledger, unknown_metrics, comparison, cross_backend_conflicts, reasons, summary}.
Consumed by the coverage stage + assemble_release fan-in. Never self-authorizes a below-target
metric — that requires an external waiver (see waiver_validator.py).
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

# metric kind -> profile coverage_targets key (verification_profile.schema.json).
# assertion has no direct profile threshold today → ungated (functional/plan closure covers it).
_KIND_TO_TARGET = {
    "line": "line", "branch": "branch", "toggle": "toggle",
    "expr": "expr", "fsm": "fsm", "functional": "functional",
}


def _derive(covered, total, excluded: int) -> tuple[int | None, float | None]:
    """Return (effective_total, value_pct). Unknown (covered/total None) → (None, None).
    NEVER fabricates 0 or 100 for an unknown metric."""
    if covered is None or total is None:
        return None, None
    eff = int(total) - int(excluded)
    if eff <= 0:
        # No measurable denominator after exclusions — value is undefined, not 0/100.
        return eff, None
    return eff, round(int(covered) / eff * 100.0, 4)


def build_ledger(raw_metrics: list[dict], profile: dict | None = None) -> dict:
    """Build a schema-conformant metric ledger + compare each metric to the profile target.

    raw_metrics entries: {metric_id, kind, backend, covered, total, excluded?, scope?,
    tool_version?, database_digest?, exclusion_ids?}. covered/total may be null (unknown)."""
    profile = profile or {}
    targets = (profile.get("coverage_targets") or {})
    reasons: list[str] = []
    ledger_rows: list[dict] = []
    unknown_metrics: list[str] = []
    comparison: dict[str, dict] = {}
    seen_key: dict[tuple, str] = {}          # (metric_id, backend) -> row detail (dup guard)
    by_metric_backends: dict[str, set] = {}   # metric_id -> {backend,...} (cross-backend guard)
    cross_backend_conflicts: list[str] = []

    for m in raw_metrics:
        mid = m.get("metric_id")
        kind = m.get("kind")
        backend = m.get("backend")
        if not mid or not kind or not backend:
            reasons.append(f"metric missing metric_id/kind/backend: {m}")
            continue
        key = (mid, backend)
        if key in seen_key:
            reasons.append(f"duplicate (metric_id,backend) row: {mid}/{backend}")
            continue
        seen_key[key] = mid
        by_metric_backends.setdefault(mid, set()).add(backend)

        covered = m.get("covered")
        total = m.get("total")
        excluded = int(m.get("excluded") or 0)
        eff, pct = _derive(covered, total, excluded)

        if pct is None or covered is None or total is None:
            # Unknown / undefined denominator — never fabricate a pass. Held out of the
            # schema-conformant ledger (value_pct is required + numeric there).
            unknown_metrics.append(f"{mid}@{backend}")
            comparison[f"{mid}@{backend}"] = {
                "backend": backend, "kind": kind, "value_pct": None,
                "target": targets.get(_KIND_TO_TARGET.get(kind, "")),
                "status": "unknown",
                "detail": "covered/total unknown or no measurable denominator — stays null, never 0/100",
            }
            reasons.append(f"{mid}@{backend}: coverage unknown (held null, not fabricated)")
            continue

        # status vs profile target
        target = targets.get(_KIND_TO_TARGET.get(kind, ""))
        if m.get("fully_excluded") is True:
            status = "excluded"
        elif target is None:
            status = "met"  # ungated kind (e.g. assertion) — no threshold to violate
        elif pct >= float(target):
            status = "met"
        else:
            status = "below_target"
            reasons.append(f"{mid}@{backend}: {pct}% < target {target}% ({kind})")

        row = {
            "metric_id": mid, "kind": kind, "backend": backend,
            "tool_version": m.get("tool_version"),
            "scope": m.get("scope"),
            "covered": int(covered), "total": int(total), "excluded": excluded,
            "effective_total": eff,
            "value_pct": pct,
            "database_digest": m.get("database_digest"),
            "exclusion_ids": list(m.get("exclusion_ids") or []),
            "status": status,
        }
        ledger_rows.append(row)
        comparison[f"{mid}@{backend}"] = {
            "backend": backend, "kind": kind, "value_pct": pct,
            "target": target, "status": status,
        }

    # cross-backend merge guard: a metric_id observed under >1 backend must stay separate.
    for mid, backends in by_metric_backends.items():
        if len(backends) > 1:
            cross_backend_conflicts.append(f"{mid}: {sorted(backends)}")
            reasons.append(
                f"metric_id {mid} appears under multiple backends {sorted(backends)} — "
                "kept SEPARATE (never merged/averaged); use a backend-qualified metric_id")

    below = [k for k, v in comparison.items() if v["status"] == "below_target"]
    valid = (len(unknown_metrics) == 0 and len(below) == 0
             and len(cross_backend_conflicts) == 0
             and not any(r.startswith(("metric missing", "duplicate")) for r in reasons))

    return {
        "valid": valid,
        "ledger": {"schema_version": "1.0", "metrics": ledger_rows},
        "unknown_metrics": unknown_metrics,
        "below_target": below,
        "cross_backend_conflicts": cross_backend_conflicts,
        "comparison": comparison,
        "reasons": reasons,
        "summary": f"{len(ledger_rows)} metric(s) ledgered, {len(below)} below target, "
                   f"{len(unknown_metrics)} unknown, {len(cross_backend_conflicts)} cross-backend conflict(s)",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Per-metric coverage ledger + profile comparison (no cross-backend merge).")
    ap.add_argument("--metrics-json", required=True, help="JSON list of raw metric rows")
    ap.add_argument("--profile-json", default=None, help="verification profile (coverage_targets authority)")
    ap.add_argument("--out", default=None, help="write the schema-conformant ledger here")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    raw = json.loads(Path(args.metrics_json).read_text())
    if isinstance(raw, dict):
        raw = raw.get("metrics", [])
    profile = json.loads(Path(args.profile_json).read_text()) if args.profile_json else {}
    r = build_ledger(raw, profile)
    if args.out:
        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(r["ledger"], indent=2))
    print(json.dumps(r, indent=2 if args.pretty else None))
    return 0 if r["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
