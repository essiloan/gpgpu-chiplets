#!/home/s8/Babel/.venv/bin/python
"""validate_rtl_fanin.py — dependency-aware RTL fan-in checker (release gate engine).

A single matching rtl_candidate_id is NOT sufficient (mirrors synth_fanin.py /
validate_pd_fanin.py): the MAS/ownership/profile/source-set inputs can each differ while
the candidate id is identical, and a tool_error in the static stage must NEVER aggregate
to a release pass. This validator joins the candidate identity + input_ids provenance
vector across the 5 stage reports (+ optional release) and confirms the release
preconditions:

  all_stages_present ................ contract/implementation/integration/static/review present
  all_stages_passed_no_tool_error ... every gating stage status == pass (no tool_error/partial/unknown/fail)
  rtl_candidate_id_agreement ........ integration/static/review (+release) share one RTL-Cxxxx
  input_set_agreement ............... mas/ownership/profile ids agree across consumers
  no_blocking_review_finding ........ review findings[].blocking all false
  frozen_integrity_match ............ read-only-exact-digest partitions unchanged (expected==actual)
  evidence_grade_floor_met .......... MIN grade >= profile-required floor
  exact_byte_promotion .............. release.candidate_sha256 == promoted (when release present)

Output validates against rtl_fanin.schema.json: {valid, checks[], reasons[], summary{}}.
checks is an ARRAY of {name,pass,detail}; summary is an OBJECT rollup. Exit 0 iff valid.
The release worker calls this before promotion; the handoff hook calls it on the
ready-for-verification write.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

GATING_STAGES = ["contract", "implementation", "integration", "static", "review"]
ALL_STAGES = GATING_STAGES + ["release"]  # release optional at fan-in time
NON_PASS = {"tool_error", "partial", "unknown", "fail", "not_run"}

GRADE_ORDER = {"regex-advisory": 0, "syntax-style": 1, "compile-elaborated": 2,
               "superlint-structural": 3, "superlint-formal": 4}
# profile.release_claim -> minimum acceptable MIN evidence_grade floor.
RELEASE_CLAIM_FLOOR = {
    "compile-only": "compile-elaborated",
    "structural-lint": "superlint-structural",
    "formal-lint": "superlint-formal",
}


def _load_reports(reports_dir: str | Path) -> dict[str, dict]:
    """Load one report per stage. PREFERS the canonical exact-name `rtl_<stage>_report.json`
    over any archived/suffixed variant (`rtl_<stage>_report.RTL-C-xxxx-archived.json`,
    `...-prefinal-...`, `...-fresh-evidence-...`, `..._<wp>.json`, etc.). A prior first-match-wins
    glob could let an ARCHIVED stale-candidate snapshot shadow the canonical report and break
    rtl_candidate_id_agreement (bug found 2026-07-23). Canonical name wins; suffixed variants
    only fill a stage the canonical file did not provide."""
    d = Path(reports_dir)
    canonical: dict[str, dict] = {}
    fallback: dict[str, dict] = {}
    seen: set = set()
    for p in list(d.glob("rtl_*_report*.json")) + list(d.rglob("rtl_*_report*.json")):
        rp = p.resolve()
        if rp in seen:
            continue
        seen.add(rp)
        try:
            rec = json.loads(p.read_text())
        except Exception:  # noqa: BLE001
            continue
        stg = rec.get("stage") or _infer_stage_from_name(p.name)
        if not stg:
            continue
        is_canonical = p.name == f"rtl_{stg}_report.json"
        if is_canonical:
            canonical[stg] = rec  # exact canonical name always wins (last canonical wins if dup)
        elif stg not in fallback:
            fallback[stg] = rec
    # canonical takes precedence; fallback only fills stages with no canonical file.
    return {**fallback, **canonical}


def _infer_stage_from_name(name: str) -> str | None:
    for s in ALL_STAGES:
        if f"rtl_{s}_report" in name:
            return s
    return None


def _get(report: dict, *path, default=None):
    cur = report
    for k in path:
        if not isinstance(cur, dict):
            return default
        cur = cur.get(k)
    return cur if cur is not None else default


def _rc_id(report: dict) -> str | None:
    v = report.get("rtl_candidate_id")
    return v if isinstance(v, str) else None


def check_fanin(reports: dict[str, dict], profile: dict | None = None) -> dict:
    checks: list[dict] = []
    reasons: list[str] = []

    def add(name, ok, detail):
        checks.append({"name": name, "pass": bool(ok), "detail": detail})
        if not ok:
            reasons.append(f"{name}: {detail}")

    # 1. presence (release optional)
    missing = [s for s in GATING_STAGES if s not in reports]
    add("all_stages_present", not missing,
        f"missing: {missing}" if missing else "all 5 gating stages present")

    # 2. all gating stages passed, none tool_error/partial/unknown/fail
    bad = [f"{s}={reports.get(s, {}).get('status')}" for s in GATING_STAGES
           if reports.get(s, {}).get("status") in NON_PASS or s not in reports]
    add("all_stages_passed_no_tool_error", not bad,
        f"non-pass: {bad}" if bad else "every gating stage passed (no tool_error/partial/unknown)")

    # 3. rtl_candidate_id agreement across integration + evaluators (+release when present).
    #    Sealed by integration; contract/implementation precede the seal so are not required
    #    to carry it.
    integ_rc = _rc_id(reports.get("integration", {}))
    rc_mismatch = []
    for s in ("static", "review", "release"):
        if reports.get(s) and _rc_id(reports.get(s, {})) != integ_rc:
            rc_mismatch.append(f"{s}={_rc_id(reports.get(s, {}))}")
    add("rtl_candidate_id_agreement", integ_rc is not None and not rc_mismatch,
        f"integration={integ_rc}; mismatched: {rc_mismatch}" if rc_mismatch else f"all at {integ_rc}")

    # 4. input-set agreement (mas/ownership/profile ids consistent across consumers)
    ref_mas = _get(reports.get("contract", {}), "input_ids", "mas_set_id")
    ref_own = _get(reports.get("contract", {}), "input_ids", "ownership_manifest_id") \
        or _get(reports.get("contract", {}), "ownership_manifest_id")
    ref_cp = _get(reports.get("contract", {}), "compile_profile_id") \
        or _get(reports.get("contract", {}), "input_ids", "compile_profile_id")
    id_mismatch = []
    for s in ("implementation", "integration", "static", "review"):
        r = reports.get(s, {})
        if r:
            m = _get(r, "input_ids", "mas_set_id")
            if ref_mas and m is not None and m != ref_mas:
                id_mismatch.append(f"{s}.mas={m}")
            o = _get(r, "input_ids", "ownership_manifest_id")
            if ref_own and o is not None and o != ref_own:
                id_mismatch.append(f"{s}.own={o}")
            c = _get(r, "input_ids", "compile_profile_id")
            if ref_cp and c is not None and c != ref_cp:
                id_mismatch.append(f"{s}.compile={c}")
    add("input_set_agreement", not id_mismatch,
        f"mas={ref_mas} own={ref_own} compile={ref_cp}; drift: {id_mismatch}"
        if id_mismatch else f"input sets consistent (mas={ref_mas})")

    # 5. no blocking review finding
    review = reports.get("review", {})
    blocking = [f.get("finding_id", "?") for f in (_get(review, "findings", default=[]) or [])
                if f.get("blocking") is True]
    add("no_blocking_review_finding", not blocking,
        f"blocking findings: {blocking}" if blocking else "no blocking review finding")

    # 6. frozen-source integrity match (read-only-exact-digest partitions unchanged).
    #    Recorded on the release report; when release is absent this is deferred to the
    #    release worker (which computes actual vs expected) — treated as pass at pre-promote
    #    fan-in, mirroring synth's optional exact-byte check.
    rel = reports.get("release")
    if rel:
        fi = _get(rel, "frozen_integrity", default={}) or {}
        fmatch = fi.get("match")
        exp, act = fi.get("expected_digest"), fi.get("actual_digest")
        add("frozen_integrity_match", fmatch is True,
            f"expected={exp} actual={act} match={fmatch}")
    else:
        add("frozen_integrity_match", True,
            "release report not yet produced (pre-promote fan-in); frozen integrity verified by promote_rtl_candidate.py")

    # 7. evidence_grade floor met (MIN grade >= profile release_claim floor)
    # Only the lint/compile evaluator stages contribute to the MIN. Non-lint stages
    # (contract, implementation, review) legitimately have no MEANINGFUL evidence_grade and MUST
    # NOT be treated as their grade — a contract report carrying syntax-style(1) (it never
    # compiles, so its ceiling is syntax-style) or an implementation grade would pin the MIN
    # below the compile-elaborated floor regardless of how clean the static evidence is
    # (EVIDENCE_OWNED_BY_STATIC: static/integration are the grade authority). Restrict the
    # contributing set to the stages whose evidence_grade reflects real tool depth.
    _GRADE_CONTRIBUTING_STAGES = ("integration", "static", "release")
    grades = [reports[s]["evidence_grade"] for s in _GRADE_CONTRIBUTING_STAGES
              if s in reports and reports[s].get("evidence_grade")]
    min_rank = min((GRADE_ORDER.get(g, 0) for g in grades), default=0)
    min_grade = next(k for k, v in GRADE_ORDER.items() if v == min_rank)
    claim = (profile or {}).get("release_claim", "structural-lint")
    floor = RELEASE_CLAIM_FLOOR.get(claim, "superlint-structural")
    floor_ok = min_rank >= GRADE_ORDER.get(floor, 3)
    add("evidence_grade_floor_met", floor_ok,
        f"min_grade={min_grade} required_floor={floor} (release_claim={claim}; "
        f"contributing stages={[s for s in _GRADE_CONTRIBUTING_STAGES if s in reports and reports[s].get('evidence_grade')]})")


    # 8. exact-byte promotion (release optional at fan-in time)
    if not rel:
        add("exact_byte_promotion", True,
            "release report not yet produced (pre-promote fan-in); exact-byte verified by promote_rtl_candidate.py")
    else:
        cand = _get(rel, "candidate_sha256") or _get(rel, "metrics", "candidate_sha256")
        prom_outputs = rel.get("promoted_outputs") or []
        # promoted outputs must each be a subset with a sha; a mismatched promote is a fail.
        prom_shas = {o.get("sha256") for o in prom_outputs if o.get("sha256")}
        # When a candidate sha is recorded it MUST appear among the promoted shas (exact-byte).
        # No candidate sha (older release report) or no promoted outputs → deferred to
        # promote_rtl_candidate.py, treated as pass here.
        ok = (cand is None) or (not prom_shas) or (cand in prom_shas)
        add("exact_byte_promotion", ok,
            f"candidate={cand} promoted_shas={sorted(prom_shas)}" if not ok else "exact-byte promotion holds")

    passed = sum(1 for c in checks if c["pass"])
    summary = {
        "candidate_id": integ_rc,
        "evidence_grade": min_grade,
        "stages_present": [s for s in GATING_STAGES if s in reports],
        "blocking_findings": len(blocking),
        "frozen_match": (_get(rel, "frozen_integrity", "match") if rel else None),
        "checks_passed": passed,
        "checks_total": len(checks),
        "text": f"{passed}/{len(checks)} fan-in checks passed",
    }
    return {"valid": len(reasons) == 0, "checks": checks, "reasons": reasons, "summary": summary}


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for anc in here.parents:
        if (anc / ".claude" / "schemas" / "rtl_fanin.schema.json").is_file():
            return anc
    return Path.cwd()


def _validate_output(result: dict) -> None:
    import jsonschema
    sp = _harness_root() / ".claude" / "schemas" / "rtl_fanin.schema.json"
    if sp.is_file():
        jsonschema.Draft7Validator(json.loads(sp.read_text())).validate(result)


def main() -> int:
    ap = argparse.ArgumentParser(description="RTL dependency-aware fan-in validator.")
    ap.add_argument("--reports-dir", required=True)
    ap.add_argument("--profile-json", default=None, help="rtl_profile dict (enforces the release_claim evidence floor)")
    ap.add_argument("--pretty", action="store_true")
    ap.add_argument("--no-validate", action="store_true", help="skip output schema validation")
    args = ap.parse_args()
    profile = None
    if args.profile_json:
        try:
            profile = json.loads(Path(args.profile_json).read_text())
        except Exception:  # noqa: BLE001
            profile = None
    reports = _load_reports(args.reports_dir)
    result = check_fanin(reports, profile)
    if not args.no_validate:
        _validate_output(result)
    print(json.dumps(result, indent=2 if args.pretty else None))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
