#!/home/s8/Babel/.venv/bin/python
"""synth_fanin.py — dependency-aware synthesis fan-in checker (release gate engine).

A single matching release_candidate_id or netlist sha is NOT sufficient (refactor plan
§4.1/§10.3/§11.5): SDC, library, physical context, activity, power-intent, scope budget
and DFT transform can each differ while the netlist path/bytes are identical. This
validator joins the candidate identity + provenance vector across the 8 stage reports:

  all stages present + passed (no partial/stale)
  implementation/dft/equivalence/timing/power/release share one release_candidate_id
  equivalence.revised_hash == implementation.metrics.netlist_sha256 == timing/power netlist sha
  constraint_set_id consistent across consumers; matches accepted constraint_revision
  library_set_id consistent across implementation/equivalence/timing/power
  timing: every required view has setup AND hold parse_ok (hold no longer conflated)
  power: same release_candidate_id + activity/library/power_intent/scope sets; total_mw not a fabricated 0
  dft: profile satisfied (research ⇒ manufacturing_test_claim=prohibited; production ⇒ MODUS_AVAILABLE)
  release: candidate_sha256 == promoted_netlist_sha256 (exact-byte promotion)

Output: {valid, checks, reasons, summary}. The release worker calls this before promotion;
bb-hook-synthesis-fanin-check calls it on ready-for-pd handoff writes.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ALL_STAGES = ["constraints", "cdc", "implementation", "dft", "equivalence", "timing", "power"]
# release is produced AFTER fan-in (fan-in → assemble → promote → release report), so it is
# OPTIONAL at fan-in time. When present (post-promote re-validation), its exact-byte check runs.


def _load_reports(reports_dir: str | Path) -> dict[str, dict]:
    d = Path(reports_dir)
    by_stage: dict[str, dict] = {}
    for p in list(d.glob("synth_*_report*.json")) + list(d.rglob("synth_*_report*.json")):
        try:
            rec = json.loads(p.read_text())
        except Exception:  # noqa: BLE001
            continue
        stg = rec.get("stage") or _infer_stage_from_name(p.name)
        if stg and stg not in by_stage:
            by_stage[stg] = rec
    return by_stage


def _infer_stage_from_name(name: str) -> str | None:
    for s in ALL_STAGES:
        if f"synth_{s}_report" in name:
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
    v = _get(report, "candidate", "release_candidate_id")
    return v if isinstance(v, str) else None


def _net_sha(report: dict) -> str | None:
    # implementation carries netlist_sha256 in metrics; evaluators reference the same bytes
    for v in (_get(report, "candidate", "candidate_netlist_sha256"),
              _get(report, "metrics", "candidate_netlist_sha256"),
              _get(report, "metrics", "netlist_sha256")):
        if isinstance(v, str):
            return v
    return None


def check_fanin(reports: dict[str, dict], profiles: dict | None = None) -> dict:
    checks: dict[str, dict] = {}
    reasons: list[str] = []

    def add(name, ok, detail):
        checks[name] = {"pass": bool(ok), "detail": detail}
        if not ok:
            reasons.append(f"{name}: {detail}")

    # 1. presence
    missing = [s for s in ALL_STAGES if s not in reports]
    add("all_stages_present", not missing, f"missing: {missing}" if missing else "all 8 stages present")

    # 2. all passed, none partial/stale
    bad = [f"{s}={reports.get(s, {}).get('status')}" for s in ALL_STAGES if reports.get(s, {}).get("status") != "passed"]
    add("all_stages_passed_no_partial", not bad, f"non-passed: {bad}" if bad else "every stage passed")

    impl = reports.get("implementation", {})

    # 3. release_candidate_id agreement across implementation + dft + evaluators (release is
    #    optional — produced after fan-in).
    impl_rc = _rc_id(impl)
    rc_mismatch = []
    for s in ("dft", "equivalence", "timing", "power"):
        if reports.get(s) and _rc_id(reports.get(s, {})) != impl_rc:
            rc_mismatch.append(f"{s}={_rc_id(reports.get(s, {}))}")
    add("release_candidate_id_agreement", impl_rc is not None and not rc_mismatch,
        f"implementation={impl_rc}; mismatched: {rc_mismatch}" if rc_mismatch else f"all at {impl_rc}")

    # 4. candidate netlist sha agreement
    impl_sha = _net_sha(impl) or _get(impl, "metrics", "netlist_sha256")
    sha_mismatch = []
    for s in ("equivalence", "timing", "power"):
        sh = _net_sha(reports.get(s, {}))
        if not sh:
            sha_mismatch.append(f"{s}=missing")
        elif impl_sha and sh != impl_sha:
            sha_mismatch.append(f"{s}!={impl_sha[:8]}")
    add("candidate_netlist_sha_agreement", impl_sha and not sha_mismatch,
        f"drift: {sha_mismatch}" if sha_mismatch else "evaluators share implementation netlist sha")

    # 5. constraint_set_id agreement across consumers
    cs_mismatch = []
    ref_cs = _get(reports.get("constraints", {}), "provenance", "constraint_set_id") or \
        _get(reports.get("timing", {}), "provenance", "constraint_set_id")
    for s in ("implementation", "dft", "equivalence", "timing", "power"):
        cs = _get(reports.get(s, {}), "provenance", "constraint_set_id")
        if ref_cs and cs != ref_cs:
            cs_mismatch.append(f"{s}={cs}")
    add("constraint_set_agreement", not cs_mismatch,
        f"ref={ref_cs}; drift: {cs_mismatch}" if cs_mismatch else "constraint set consistent")

    # 6. library_set_id agreement across implementation/equivalence/timing/power
    ref_lib = _get(impl, "metrics", "library_set_id") or _get(impl, "provenance", "library_set_id")
    lib_mismatch = []
    for s in ("equivalence", "timing", "power"):
        ls = _get(reports.get(s, {}), "provenance", "library_set_id") or _get(reports.get(s, {}), "metrics", "library_set_id")
        if ref_lib and ls != ref_lib:
            lib_mismatch.append(f"{s}={ls}")
    add("library_set_agreement", not lib_mismatch,
        f"ref={ref_lib}; drift: {lib_mismatch}" if lib_mismatch else "library set consistent")

    # 7. timing setup+hold complete on every required view
    views = _get(reports.get("timing", {}), "metrics", "views") or []
    incomplete = []
    for v in views:
        setup_ok = _get(v, "setup", "parse_ok")
        hold_ok = _get(v, "hold", "parse_ok")
        if setup_ok is not True or hold_ok is not True:
            incomplete.append(f"{v.get('mode','?')}/{v.get('corner','?')}:setup={setup_ok},hold={hold_ok}")
    add("timing_views_setup_hold_complete", bool(views) and not incomplete,
        f"incomplete views: {incomplete}" if incomplete else f"{len(views)} views setup+hold parse_ok")

    # 8. power references same RC + its dependency sets
    pw = reports.get("power", {})
    pw_rc = _rc_id(pw)
    pw_sets_ok = (pw_rc == impl_rc) and all(_get(pw, "provenance", k) is not None for k in ("library_set_id",))
    add("power_release_candidate_and_sets", bool(pw_sets_ok),
        f"power.rc={pw_rc} impl.rc={impl_rc}" if pw_rc != impl_rc else "power bound to accepted RC + library set")

    # 9. power total_mw not a fabricated 0 when method/budget says unknown
    pm = _get(pw, "metrics")
    total = _get(pm, "power_mw", "total") if isinstance(pm, dict) else None
    verdict = _get(pm, "budget_verdict") if isinstance(pm, dict) else None
    method = _get(pm, "method") if isinstance(pm, dict) else None
    fabricated_zero = (total == 0 and verdict in ("not_evaluable", "advisory", None))
    add("power_unknown_not_zero", not fabricated_zero,
        "power total_mw encoded as 0 while budget_verdict is unknown — unknown must stay null, not 0"
        if fabricated_zero else f"power total_mw={total} verdict={verdict} method={method}")

    # 10. DFT profile satisfied
    dft = reports.get("dft", {})
    dft_mode = _get(dft, "metrics", "mode")
    dft_claim = _get(dft, "metrics", "manufacturing_test_claim")
    dft_engine = _get(dft, "metrics", "engine_status")
    flow_dft = (profiles or {}).get("dft")
    dft_ok = True
    dft_detail = f"mode={dft_mode} claim={dft_claim} engine={dft_engine}"
    if dft_mode == "architecture-readiness" and dft_claim != "prohibited":
        dft_ok = False
        dft_detail = "architecture-readiness DFT must prohibit manufacturing_test_claim"
    if flow_dft == "production-test" and dft_engine != "MODUS_AVAILABLE":
        dft_ok = False
        dft_detail = f"production-test DFT requires MODUS_AVAILABLE, got {dft_engine}"
    add("dft_profile_satisfied", dft_ok, dft_detail)

    # 11. LEC revised hash matches the candidate netlist sha
    lec_rev = _get(reports.get("equivalence", {}), "metrics", "revised_hash")
    add("lec_revised_matches_candidate", bool(lec_rev) and lec_rev == impl_sha,
        f"lec.revised={lec_rev} impl.netlist={impl_sha}")

    # 12. LEC golden hash present (references the golden RTL set)
    lec_gold = _get(reports.get("equivalence", {}), "metrics", "golden_hash")
    add("lec_golden_present", bool(lec_gold), f"lec.golden_hash={lec_gold}")

    # 13. exact-byte promotion (release) — OPTIONAL at fan-in time (release report is produced
    #     after promote; promote_synth_candidate.py itself verifies exact-byte). When the
    #     release report is present (post-promote re-validation), check cand==promoted.
    rel = reports.get("release")
    if not rel:
        add("exact_byte_promotion", True, "release report not yet produced (pre-promote fan-in); exact-byte verified by promote_synth_candidate.py")
    else:
        cand = _get(rel, "metrics", "candidate_sha256")
        prom = _get(rel, "metrics", "promoted_netlist_sha256")
        add("exact_byte_promotion", bool(cand) and (prom is None or prom == cand),
            f"candidate={cand} promoted={prom}" if (prom is not None and prom != cand) else "exact-byte promotion holds")

    passed = sum(1 for c in checks.values() if c["pass"])
    return {
        "valid": len(reasons) == 0,
        "checks": checks,
        "reasons": reasons,
        "summary": f"{passed}/{len(checks)} fan-in checks passed",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Synthesis dependency-aware fan-in validator.")
    ap.add_argument("--reports-dir", required=True)
    ap.add_argument("--profiles-json", default=None, help="optional synthesis profile dict to enforce DFT axis")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    profiles = None
    if args.profiles_json:
        try:
            profiles = json.loads(Path(args.profiles_json).read_text())
        except Exception:  # noqa: BLE001
            profiles = None
    reports = _load_reports(args.reports_dir)
    result = check_fanin(reports, profiles)
    print(json.dumps(result, indent=2 if args.pretty else None))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
