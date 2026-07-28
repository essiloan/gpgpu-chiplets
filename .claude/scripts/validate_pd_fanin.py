#!/home/s8/Babel/.venv/bin/python
"""validate_pd_fanin.py — dependency-aware PD fan-in checker (release gate engine).

A single matching physical_revision / checkpoint hash is NOT sufficient (refactor plan
§4.13/§10.3): SDC, QRC parasitics, activity, deck and blackbox setup can each differ while
the checkpoint bytes are identical. This validator checks the full provenance vector across
the 7 stage reports + release:

  implementation.physical_revision == extraction == timing == power == physverify == lec
  AND all read-only physical_checkpoint.sha256 == implementation's
  AND timing.parasitic_set_id == power.parasitic_set_id == extraction.parasitic_set_id
  AND timing.constraint_set_id / analysis_view_set_id present
  AND power.activity_set_id present (else a recorded CLAIM_GAP, not a silent pass)
  AND physverify.deck_set_id present
  AND lec.revised_netlist_hash == implementation.metrics.postroute_netlist_hash
  AND every required stage status == passed AND none stale
  AND release.promoted_release_sha256 == release.candidate_sha256 (when promoted)

Output: {valid, checks:{name:{pass,detail}}, reasons[]}. The release worker calls this
before promotion; bb-hook-pd-fanin-check calls it on signoff writes (Stage 1).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_pd_profile import validate_profile as _validate_pd_profile  # type: ignore

READ_ONLY = ["extraction", "timing", "power", "physverify", "lec"]
ALL_STAGES = ["floorplan", "implementation"] + READ_ONLY + ["release"]


def _load_reports(reports_dir: str | Path) -> dict[str, dict]:
    d = Path(reports_dir)
    by_stage: dict[str, dict] = {}
    # Accept either a flat dir of pd_<stage>_report.json or nested <stage>/pd_<stage>_report_*.json
    for p in list(d.glob("pd_*_report*.json")) + list(d.rglob("pd_*_report*.json")):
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
        if f"pd_{s}_report" in name:
            return s
    return None


def _get(report: dict, *path, default=None):
    cur = report
    for k in path:
        if not isinstance(cur, dict):
            return default
        cur = cur.get(k)
    return cur if cur is not None else default


def check_fanin(reports: dict[str, dict], profiles: dict | None = None) -> dict:
    checks: dict[str, dict] = {}
    reasons: list[str] = []

    def add(name, ok, detail):
        checks[name] = {"pass": bool(ok), "detail": detail}
        if not ok:
            reasons.append(f"{name}: {detail}")

    # 1. presence
    missing = [s for s in ALL_STAGES if s not in reports]
    add("all_stages_present", not missing, f"missing stages: {missing}" if missing else "all 8 stages present")

    # 2. all required stage statuses == passed, none stale
    bad_status = []
    for s in ALL_STAGES:
        st = reports.get(s, {}).get("status")
        if st != "passed":
            bad_status.append(f"{s}={st}")
    add("all_stages_passed", not bad_status, f"non-passed: {bad_status}" if bad_status else "every required stage passed")

    # 3. physical_revision agreement across implementation + read-only closure + release
    impl = reports.get("implementation", {})
    impl_rev = impl.get("physical_revision")
    impl_ckpt = _get(impl, "physical_checkpoint", "sha256")
    rev_mismatch = []
    for s in READ_ONLY + ["release"]:
        r = reports.get(s, {})
        if r.get("physical_revision") != impl_rev:
            rev_mismatch.append(f"{s}={r.get('physical_revision')}")
    add("physical_revision_agreement", impl_rev is not None and not rev_mismatch,
        f"implementation P{impl_rev}; mismatched: {rev_mismatch}" if rev_mismatch else f"all at P{impl_rev}")

    # 4. physical_checkpoint.sha256 identical across read-only closure stages (same bytes)
    ckpt_mismatch = []
    for s in READ_ONLY:
        sha = _get(reports.get(s, {}), "physical_checkpoint", "sha256")
        if not sha:
            ckpt_mismatch.append(f"{s}=missing")
        elif impl_ckpt and sha != impl_ckpt:
            ckpt_mismatch.append(f"{s}!={impl_ckpt[:8]}")
    add("checkpoint_sha_agreement", not ckpt_mismatch,
        f"checkpoint sha drift: {ckpt_mismatch}" if ckpt_mismatch else "all closure stages share implementation checkpoint")

    # 5. parasitic_set_id: timing & power consume extraction's
    ex_para = _get(reports.get("extraction", {}), "provenance", "parasitic_set_id")
    para_mismatch = []
    for s in ("timing", "power"):
        sp = _get(reports.get(s, {}), "provenance", "parasitic_set_id")
        if not ex_para or sp != ex_para:
            para_mismatch.append(f"{s}={sp}")
    add("parasitic_set_agreement", ex_para and not para_mismatch,
        f"extraction={ex_para}; drift: {para_mismatch}" if para_mismatch else "timing+power reuse extraction parasitic set")

    # 6. timing constraint + analysis-view set
    tcs = _get(reports.get("timing", {}), "provenance", "constraint_set_id")
    tav = _get(reports.get("timing", {}), "provenance", "analysis_view_set_id")
    add("timing_constraint_set", bool(tcs), f"constraint_set_id={tcs}")
    add("timing_analysis_view_set", bool(tav), f"analysis_view_set_id={tav}")

    # 7. power activity set (CLAIM_GAP if absent — recorded, not a silent pass)
    pact = _get(reports.get("power", {}), "provenance", "activity_set_id")
    add("power_activity_set", bool(pact),
        f"activity_set_id={pact}" if pact else "no activity_set_id — static-only assumption; release must record CLAIM_GAP")

    # 8. physverify deck set
    pdeck = _get(reports.get("physverify", {}), "provenance", "deck_set_id")
    add("physverify_deck_set", bool(pdeck), f"deck_set_id={pdeck}")

    # 9. LEC revised netlist hash == implementation post-route netlist hash
    lec_rev_hash = _get(reports.get("lec", {}), "metrics", "revised_netlist_hash")
    impl_net_hash = _get(impl, "metrics", "postroute_netlist_hash")
    add("lec_revised_matches_implementation",
        bool(lec_rev_hash) and lec_rev_hash == impl_net_hash,
        f"lec.revised={lec_rev_hash} impl.postroute={impl_net_hash}")

    # 10. release exact-byte promotion
    rel = reports.get("release", {})
    cand = _get(rel, "metrics", "candidate_sha256")
    prom = _get(rel, "metrics", "promoted_release_sha256")
    add("release_exact_byte_promotion",
        bool(cand) and (prom is None or prom == cand),  # not-yet-promoted is allowed; a mismatched promote is not
        f"candidate={cand} promoted={prom}")

    # Optional profile enforcement (mirrors synth_fanin --profiles-json): when a PD profile
    # is supplied, the release_claim/physverify/power axes must be satisfied against the
    # assembled evidence — an in-design DRC result can never substitute for a foundry claim.
    if profiles:
        ev = {
            "power_closed": (_get(reports.get("power", {}), "metrics", "activity_coverage_pct") is not None
                             and _get(reports.get("power", {}), "metrics", "activity_source") == "dynamic-file"),
            "activity_set_id": _get(reports.get("power", {}), "provenance", "activity_set_id"),
            "foundry_deck_used": _get(reports.get("physverify", {}), "metrics", "foundry_deck_used") is True,
            "timing_engine_actual": _get(reports.get("timing", {}), "engine", "actual"),
            "lvs_physical_claim": False,  # LEC is logical equivalence, never physical LVS
        }
        pr = _validate_pd_profile(profiles, ev)
        checks["profile_satisfied"] = {"pass": pr["valid"], "detail": "; ".join(pr["reasons"]) or "all PD profile axes satisfied"}
        if not pr["valid"]:
            reasons.append(f"profile_satisfied: {', '.join(pr['reasons'])}")

    passed = sum(1 for c in checks.values() if c["pass"])
    return {
        "valid": len(reasons) == 0,
        "checks": checks,
        "reasons": reasons,
        "summary": f"{passed}/{len(checks)} fan-in checks passed",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="PD dependency-aware fan-in validator.")
    ap.add_argument("--reports-dir", required=True, help="dir containing the pd_<stage>_report*.json")
    ap.add_argument("--profiles-json", default=None,
                    help="optional PD profile (pd_profile.schema.json) — enforces the release_claim/physverify/power axes at fan-in")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    reports = _load_reports(args.reports_dir)
    profiles = json.loads(Path(args.profiles_json).read_text()) if args.profiles_json else None
    result = check_fanin(reports, profiles)
    print(json.dumps(result, indent=2 if args.pretty else None))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
