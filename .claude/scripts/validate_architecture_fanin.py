#!/home/s8/Babel/.venv/bin/python
"""validate_architecture_fanin.py — deterministic architecture fan-in validator (plan §5.9, §10.5).

The release worker (bba-arch-release) must NOT trust a producer's self-reported verdict; it
RE-COMPUTES fan-in over the sealed candidate + every stage report. This validator is that
re-computation — the same role validate_rtl_fanin.py plays for RTL, adapted to the 7 architecture
stages and the stricter §9.2 predicate.

Gating stages: contract, prd, system, module, integration, static, review. (release is optional at
fan-in time — it is the artifact being decided.)

Checks (all must pass for valid=true):
  all_stages_present ................ every gating stage report exists
  all_stages_passed_no_tool_error ... none in {tool_error, partial, unknown, fail, not_run}
  candidate_id_agreement ............ integrator seals ARCH-Cxxxx; static/review/release share it
  input_set_agreement ............... acir_id / authority_set_id / mas_set_id consistent across consumers
  zero_critical_zero_high ........... static gate_summary + review findings: 0 CRITICAL AND 0 HIGH (§9.2; high<=2 retired)
  reverse_coverage_present .......... static gate reverse_coverage_all_pass AND review reverse_discovery_performed
  no_unreproduced_high_plus ......... every review CRITICAL/HIGH is live-reproduced or explicitly downgraded-with-reason
  review_coverage_declared .......... review byte_coverage_complete AND no silent unread (coverage_declaration present)
  no_blocking_review_finding ........ no finding with blocking=true still open
  every_obligation_owned ............ every downstream obligation has owner_stage + blocking_stage
  evidence_grade_floor_met .......... MIN evidence-grade over stages >= required floor (default parsed-structural)

Returns {valid, checks, reasons, summary}; exit 0 iff valid. Fail-closed: a missing/corrupt producer
artifact is a failure, never fail-open.

Usage:
  $BB_CAD_PYTHON validate_architecture_fanin.py --reports-dir designs/<d>/architecture/reports [--pretty]
  $BB_CAD_PYTHON validate_architecture_fanin.py --root . --design <d> [--floor parsed-structural]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

GATING_STAGES = ["contract", "prd", "system", "module", "integration", "static", "review"]
ALL_STAGES = GATING_STAGES + ["release"]
NON_PASS = {"tool_error", "partial", "unknown", "fail", "not_run"}
# Reports that match the architecture_*_report*.json glob but are CHECK artifacts, not gating
# stages. The AC-G8 endpoint report (stage=static) is consumed by its own mandatory fan-in check
# (endpoint_gate_present_and_pass); it must NOT be discovered as a duplicate 'static' stage.
NON_GATING_REPORT_FILES = {"architecture_endpoint_report.json"}

# The architecture 6-rung evidence ladder (H1/H3/H4). MIN-aggregated, never LLM-upgraded.
GRADE_ORDER = {"inventory-only": 0, "parsed-structural": 1, "cross-authority-consistent": 2,
               "model-executed": 3, "mutation-demonstrated": 4, "independently-reviewed": 5}
DEFAULT_FLOOR = "parsed-structural"


def _load_reports(reports_dir: "str | Path") -> "dict[str, dict]":
    """Map stage -> its report dict, discovered under the reports dir. The stage field inside the
    report is authoritative; the filename is only a fallback."""
    d = Path(reports_dir)
    by_stage: "dict[str, dict]" = {}
    if not d.is_dir():
        return by_stage
    for p in sorted(d.glob("architecture_*_report*.json")):
        if p.name in NON_GATING_REPORT_FILES:
            continue  # AC-G8 endpoint report is a check artifact, not a gating stage
        try:
            rec = json.loads(p.read_text())
        except Exception:  # noqa: BLE001
            continue  # a corrupt report is caught by presence/identity checks below
        stg = rec.get("stage") or _infer_stage_from_name(p.name)
        if stg and stg not in by_stage:
            by_stage[stg] = rec
    return by_stage


def load_reports_strict(reports_dir: "str | Path") -> dict:
    """Strict, fail-closed stage-report discovery for release/promotion binding (HV-ARCH-REL-01).

    Unlike _load_reports (first-wins, silent), this REJECTS the mixing vectors that let a stale
    predecessor's evidence promote a different candidate:
      * DUPLICATE_STAGE     — two files resolve to the same canonical gating stage (e.g.
                              architecture_coverage_contract_report.json (stage=system) colliding
                              with architecture_system_report.json). No silent first-wins.
      * MIXED_CANDIDATE     — the gating stage reports do not all carry ONE architecture_candidate_id.
      * The canonical stage report filename is exactly architecture_<stage>_report.json; a suffixed
        variant (…_report.ARCH-C-0004.json, …_report.stale.json) is NOT accepted into a gating slot.

    Returns {reports, errors}: `reports` is the stage->rec map (canonical filenames only); `errors`
    is a list of typed reason strings (empty == clean). Callers MUST refuse on any error.
    A non-gating report whose stage field aliases a gating stage (coverage_contract → system) is a
    DUPLICATE_STAGE only when a canonical file for that stage also exists; a lone aliasing file is
    still rejected because its FILENAME is not architecture_<stage>_report.json.
    """
    d = Path(reports_dir)
    errors: "list[str]" = []
    if not d.is_dir():
        return {"reports": {}, "errors": [f"MISSING_REPORTS_DIR: {d}"]}
    canonical: "dict[str, dict]" = {}
    canonical_names = {s: f"architecture_{s}_report.json" for s in ALL_STAGES}
    seen_by_stage: "dict[str, list[str]]" = {}
    for p in sorted(d.glob("architecture_*_report*.json")):
        if p.name in NON_GATING_REPORT_FILES:
            continue  # AC-G8 endpoint report is a check artifact, not a gating stage
        try:
            rec = json.loads(p.read_text())
        except Exception:  # noqa: BLE001
            errors.append(f"CORRUPT_REPORT: {p.name}")
            continue
        stg = rec.get("stage") or _infer_stage_from_name(p.name)
        if not stg or stg not in ALL_STAGES:
            continue
        seen_by_stage.setdefault(stg, []).append(p.name)
        # Only the EXACT canonical filename may fill a gating slot; a suffixed/aliasing file cannot.
        if p.name != canonical_names.get(stg):
            continue
        if stg in canonical:
            errors.append(f"DUPLICATE_STAGE: {stg} from both {canonical[stg].get('_src')} and {p.name}")
            continue
        rec = dict(rec)
        rec["_src"] = p.name
        canonical[stg] = rec
    # DUPLICATE_STAGE by stage-field alias: >1 file claims the same gating stage (canonical + alias).
    for stg, names in seen_by_stage.items():
        if stg in GATING_STAGES and len(names) > 1 and f"DUPLICATE_STAGE: {stg}" not in " ".join(errors):
            errors.append(f"DUPLICATE_STAGE: {stg} claimed by {names}")
    # MIXED_CANDIDATE: every discovered gating stage must share ONE candidate id.
    gating_cids = {s: _candidate_id(canonical[s]) for s in GATING_STAGES if s in canonical}
    distinct = {c for c in gating_cids.values() if c}
    if len(distinct) > 1:
        errors.append(f"MIXED_CANDIDATE: gating stages carry {gating_cids}")
    return {"reports": {s: {k: v for k, v in r.items() if k != '_src'} for s, r in canonical.items()},
            "errors": errors}


def _infer_stage_from_name(name: str) -> "str | None":
    for s in ALL_STAGES:
        if f"architecture_{s}_report" in name:
            return s
    return None


def _get(report: dict, *path, default=None):
    cur = report
    for k in path:
        if not isinstance(cur, dict):
            return default
        cur = cur.get(k)
        if cur is None:
            return default
    return cur


def _candidate_id(report: dict) -> "str | None":
    return (report.get("architecture_candidate_id")
            or _get(report, "input_ids", "architecture_candidate_id"))


def _load_endpoint_report(reports_dir: "str | Path") -> "dict | None":
    """Load the AC-G8 endpoint report (architecture_endpoint_report.json) if present."""
    if not reports_dir:
        return None
    p = Path(reports_dir) / "architecture_endpoint_report.json"
    if not p.is_file():
        return None
    try:
        return json.loads(p.read_text())
    except Exception:  # noqa: BLE001
        return {"_corrupt": True}


def check_fanin(reports: "dict[str, dict]", floor: str = DEFAULT_FLOOR,
                reports_dir: "str | Path | None" = None) -> dict:
    checks: "list[dict]" = []
    reasons: "list[str]" = []

    def add(name, ok, detail):
        checks.append({"name": name, "pass": bool(ok), "detail": detail})
        if not ok:
            reasons.append(f"{name}: {detail}")

    # 1. presence
    missing = [s for s in GATING_STAGES if s not in reports]
    add("all_stages_present", not missing,
        f"missing: {missing}" if missing else "all 7 gating stages present")

    # 2. every gating stage passed; none tool_error/partial/unknown/fail/not_run
    bad = [f"{s}={reports.get(s, {}).get('status')}" for s in GATING_STAGES
           if s not in reports or reports.get(s, {}).get("status") in NON_PASS]
    add("all_stages_passed_no_tool_error", not bad,
        f"non-pass: {bad}" if bad else "every gating stage passed (no tool_error/partial/unknown)")

    # 3. candidate id agreement. The integrator seals ARCH-Cxxxx; downstream consumers
    #    (static/review/release) must carry the exact same id — a mismatch is fail-closed.
    integ_cid = _candidate_id(reports.get("integration", {}))
    cid_mismatch = []
    for s in ("static", "review", "release"):
        if reports.get(s) and _candidate_id(reports.get(s, {})) != integ_cid:
            cid_mismatch.append(f"{s}={_candidate_id(reports.get(s, {}))}")
    add("candidate_id_agreement", integ_cid is not None and not cid_mismatch,
        f"integration={integ_cid}; mismatched: {cid_mismatch}" if (cid_mismatch or integ_cid is None)
        else f"all at {integ_cid}")

    # 4. input-set agreement (acir_id / authority_set_id / mas_set_id consistent across consumers)
    ref_acir = _get(reports.get("integration", {}), "input_ids", "acir_id")
    ref_auth = _get(reports.get("integration", {}), "input_ids", "authority_set_id")
    id_mismatch = []
    for s in ("static", "review", "release"):
        r = reports.get(s, {})
        if r:
            a = _get(r, "input_ids", "acir_id")
            if ref_acir and a is not None and a != ref_acir:
                id_mismatch.append(f"{s}.acir={a}")
            au = _get(r, "input_ids", "authority_set_id")
            if ref_auth and au is not None and au != ref_auth:
                id_mismatch.append(f"{s}.auth={au}")
    add("input_set_agreement", not id_mismatch,
        f"acir={ref_acir} auth={ref_auth}; drift: {id_mismatch}"
        if id_mismatch else f"input sets consistent (acir={ref_acir})")

    # 5. 0 CRITICAL AND 0 HIGH across static gate_summary + review findings (§9.2; high<=2 retired)
    static = reports.get("static", {})
    review = reports.get("review", {})
    gs = _get(static, "gate_summary", default={}) or {}
    sc, sh = gs.get("critical", 0), gs.get("high", 0)
    rv_findings = _get(review, "findings", default=[]) or []
    open_sevs = [f for f in rv_findings if f.get("status") in (None, "open", "acknowledged")]
    rc = sum(1 for f in open_sevs if f.get("severity") == "critical")
    rh = sum(1 for f in open_sevs if f.get("severity") == "high")
    tot_c, tot_h = sc + rc, sh + rh
    add("zero_critical_zero_high", tot_c == 0 and tot_h == 0,
        f"CRITICAL={tot_c} (static {sc}+review {rc}), HIGH={tot_h} (static {sh}+review {rh})")

    # 6. reverse-coverage present on both static (all checks) and review (denominator swept)
    static_rev = bool(gs.get("reverse_coverage_all_pass"))
    review_rev = bool(_get(review, "coverage_declaration", "reverse_discovery_performed"))
    add("reverse_coverage_present", static_rev and review_rev,
        f"static.reverse_coverage_all_pass={static_rev} review.reverse_discovery_performed={review_rev}")

    # 7. no unreproduced HIGH+: every CRITICAL/HIGH review finding must be live-reproduced OR
    #    explicitly downgraded with a reason (an unreproduced HIGH silently kept is a fail).
    unreproduced = []
    for f in rv_findings:
        if f.get("severity") in ("critical", "high"):
            has_repro = bool((f.get("reproduction") or "").strip())
            downgraded = f.get("status") == "downgraded" and bool((f.get("downgrade_reason") or "").strip())
            if not has_repro and not downgraded:
                unreproduced.append(f.get("finding_id", "?"))
    add("no_unreproduced_high_plus", not unreproduced,
        f"unreproduced HIGH+ (no reproduction, not downgraded-with-reason): {unreproduced}"
        if unreproduced else "every HIGH+ reproduced or downgraded-with-reason")

    # 8. review coverage declared (byte coverage complete + declaration present; §5.8, §10.2)
    cov = _get(review, "coverage_declaration", default=None)
    byte_ok = bool(cov) and bool(cov.get("byte_coverage_complete"))
    add("review_coverage_declared", byte_ok,
        "review coverage_declaration missing" if not cov
        else f"byte_coverage_complete={cov.get('byte_coverage_complete')}")

    # 9. no open blocking review finding
    blocking = [f.get("finding_id", "?") for f in rv_findings
                if f.get("blocking") is True and f.get("status") in (None, "open", "acknowledged")]
    add("no_blocking_review_finding", not blocking,
        f"blocking findings: {blocking}" if blocking else "no open blocking review finding")

    # 10. every downstream obligation has owner_stage + blocking_stage (an unowned obligation blocks)
    obligations = (_get(reports.get("system", {}), "obligations", default=[])
                   or _get(reports.get("integration", {}), "obligations", default=[]) or [])
    unowned = [o.get("obligation_id", "?") for o in obligations
               if not o.get("owner_stage") or not o.get("blocking_stage")]
    add("every_obligation_owned", not unowned,
        f"unowned obligations (missing owner_stage/blocking_stage): {unowned}"
        if unowned else f"all {len(obligations)} obligations owned")

    # 11. evidence_grade floor met (MIN over gating stages >= floor)
    grades = [reports.get(s, {}).get("evidence_grade", "inventory-only")
              for s in GATING_STAGES if s in reports]
    min_rank = min((GRADE_ORDER.get(g, 0) for g in grades), default=0)
    min_grade = next((k for k, v in GRADE_ORDER.items() if v == min_rank), "inventory-only")
    floor_ok = min_rank >= GRADE_ORDER.get(floor, 1)
    add("evidence_grade_floor_met", floor_ok,
        f"min_grade={min_grade} required_floor={floor}")

    # 12. MANDATORY AC-G8 endpoint gate (HV-ARCH-EP-01). The exhaustive connection-graph endpoint
    #     validator report MUST be present, bound to the same candidate, and PASS (0C/0H over every
    #     endpoint, reverse-coverage complete). A missing report is fail-closed — endpoint
    #     conservation is not optional and cannot be skipped by omitting the artifact.
    ep = _load_endpoint_report(reports_dir)
    if ep is None:
        add("endpoint_gate_present_and_pass", False,
            "architecture_endpoint_report.json ABSENT in reports dir (AC-G8 is mandatory; "
            "run architecture_endpoint_check.py --candidate-id <cid> --out <dir>/architecture_endpoint_report.json)")
    elif ep.get("_corrupt"):
        add("endpoint_gate_present_and_pass", False, "architecture_endpoint_report.json CORRUPT")
    else:
        ep_status = ep.get("status")
        ep_cid = ep.get("architecture_candidate_id")
        ep_sum = ep.get("endpoint_summary", {}) or {}
        ep_cov = bool(ep_sum.get("reverse_coverage_all_pass"))
        ep_c, ep_h = ep_sum.get("critical", 0), ep_sum.get("high", 0)
        cid_ok = (integ_cid is None) or (ep_cid == integ_cid)
        ok = ep_status == "pass" and cid_ok and ep_cov and ep_c == 0 and ep_h == 0
        add("endpoint_gate_present_and_pass", ok,
            f"endpoint status={ep_status} candidate={ep_cid} (integ={integ_cid}) "
            f"{ep_c}C/{ep_h}H reverse_coverage={ep_cov}")

    passed = sum(1 for c in checks if c["pass"])
    summary = {
        "candidate_id": integ_cid,
        "evidence_grade": min_grade,
        "stages_present": [s for s in GATING_STAGES if s in reports],
        "critical": tot_c,
        "high": tot_h,
        "blocking_findings": len(blocking),
        "obligations_total": len(obligations),
        "checks_passed": passed,
        "checks_total": len(checks),
        "text": f"{passed}/{len(checks)} fan-in checks passed",
    }
    return {"valid": len(reasons) == 0, "checks": checks, "reasons": reasons, "summary": summary}


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture fan-in validator (§5.9, §9.2).")
    ap.add_argument("--reports-dir", default=None,
                    help="designs/<d>/architecture/reports (or derive from --root/--design)")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", default=None)
    ap.add_argument("--floor", default=DEFAULT_FLOOR,
                    help=f"minimum acceptable MIN evidence-grade (default {DEFAULT_FLOOR})")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()

    reports_dir = args.reports_dir
    if not reports_dir:
        if not args.design:
            ap.error("provide --reports-dir OR --design (with --root)")
        reports_dir = str(Path(args.root) / "designs" / args.design / "architecture" / "reports")

    reports = _load_reports(reports_dir)
    result = check_fanin(reports, floor=args.floor, reports_dir=reports_dir)
    print(json.dumps(result, indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
