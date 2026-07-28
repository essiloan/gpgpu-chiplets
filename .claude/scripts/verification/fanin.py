#!/home/s8/Babel/.venv/bin/python
"""fanin.py — dependency-aware verification fan-in (release gate engine).

bba-guru-verification refactor plan §14.2 (fan-in integrity by EXACT set comparison, not a
matching count) and §11.5. A single matching verif_candidate_id is NOT sufficient — dynamic,
formal and coverage results can each consume different source/property/coverage-model sets
while the id is identical, so this validator joins the candidate identity + provenance vector
across the stage reports AND does exact set comparison of expected-vs-observed.

Set comparison (per §14.2), applied to dynamic jobs and formal partitions alike:

    missing     = expected - observed_terminal
    unexpected  = observed - expected
    duplicates  = ids whose observed count != 1
    stale       = results whose candidate_id != flow.candidate_id

Only missing = unexpected = duplicates = stale = ∅ passes. Critically, `all([])` must NOT
pass: an EMPTY expected set while the profile requires tests is a CONTRACT failure, not a
vacuous green (this is exactly the NEG-001 `all([])` bug the audit reproduced in the gate).

Produces:
  - a dynamic fan-in view  (verification_dynamic_fanin.schema.json)
  - a formal fan-in view   (verification_formal_fanin.schema.json)
  - the release {valid, checks, reasons, summary} (verif_fanin.schema.json), mirroring
    synth_fanin.py.

The release worker calls check_fanin before promotion; the verification fan-in handoff hook
calls it on ready-for-synth handoff writes.
"""
from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path

# formal property states that count as a proof for a must-prove assertion.
_PROVEN_STATES = {"proven"}


def _set_compare(expected: list[str], observed_ids: list[str],
                 stale_ids: list[str]) -> dict:
    """Exact expected-vs-observed set comparison. observed_ids may contain duplicates."""
    exp = set(expected)
    counts = Counter(observed_ids)
    observed = set(counts)
    missing = sorted(exp - observed)
    unexpected = sorted(observed - exp)
    duplicates = sorted(i for i, c in counts.items() if c != 1)
    stale = sorted(set(stale_ids))
    return {
        "expected": sorted(exp),
        "observed_terminal": sorted(observed),
        "missing": missing,
        "unexpected": unexpected,
        "duplicates": duplicates,
        "stale": stale,
    }


def build_dynamic_fanin(expected_job_ids: list[str], job_results: list[dict],
                        candidate_id: str | None) -> dict:
    """verification_dynamic_fanin view. A job is 'observed terminal' only if it has a
    terminal test_verdict; a non-pass terminal still counts as observed (present), but the
    release dynamic_quality dimension separately requires every observed verdict to be pass."""
    observed_ids: list[str] = []
    stale_ids: list[str] = []
    for j in job_results:
        jid = j.get("job_id")
        if not jid:
            continue
        observed_ids.append(jid)
        jc = j.get("candidate_id")
        # Fail-closed binding: once the flow declares an expected candidate_id, a job whose
        # candidate_id is absent/None is UNBOUND evidence and must be treated as stale — a
        # missing binding is not a licence to assume it belongs to this candidate (§14.2).
        if candidate_id is not None and jc != candidate_id:
            stale_ids.append(jid)
    cmp = _set_compare(expected_job_ids, observed_ids, stale_ids)
    valid = (not cmp["missing"] and not cmp["unexpected"]
             and not cmp["duplicates"] and not cmp["stale"])
    return {"schema_version": "1.0", **cmp, "valid": valid}


def build_formal_fanin(expected_partitions: list[str], must_prove_ids: list[str],
                       formal_results: list[dict], candidate_id: str | None,
                       property_set_id: str | None = None) -> dict:
    """verification_formal_fanin view. Partitions set-compared; a must-prove goal is satisfied
    ONLY by its correct terminal state — an assertion by status 'proven', a cover goal by status
    'covered'. Every other state (bounded/undetermined/vacuous/unreachable/not_run/tool_error)
    NEVER counts. Staleness is fail-closed: once the flow declares an expected candidate_id /
    property_set_id, a result missing that binding is UNBOUND and treated as stale."""
    observed_parts: list[str] = []
    stale_ids: list[str] = []
    satisfied_props: set[str] = set()
    for fr in formal_results:
        pid = fr.get("partition_id")
        if not pid:
            continue
        observed_parts.append(pid)
        psid = fr.get("property_set_id")
        frc = fr.get("candidate_id")
        # Fail-closed binding on BOTH the property-set id and the candidate id when known:
        # a null/absent binding is UNBOUND evidence, NOT a licence to assume it belongs to this
        # candidate/property-set (§14.2, V-01). Mirrors build_dynamic_fanin's `jc != candidate_id`.
        if (property_set_id is not None and psid != property_set_id) or \
           (candidate_id is not None and frc != candidate_id):
            stale_ids.append(pid)
        for prop in fr.get("properties", []):
            status = prop.get("status")
            kind = prop.get("kind")
            # a cover goal is satisfied by 'covered'; every other property by 'proven'.
            if (kind == "cover" and status == "covered") or \
               (kind != "cover" and status in _PROVEN_STATES):
                satisfied_props.add(prop.get("property_id"))
    cmp = _set_compare(expected_partitions, observed_parts, stale_ids)
    must_prove_unproven = sorted(set(must_prove_ids) - satisfied_props)
    valid = (not cmp["missing"] and not cmp["unexpected"] and not cmp["duplicates"]
             and not cmp["stale"] and not must_prove_unproven)
    return {
        "schema_version": "1.0",
        "expected_partitions": cmp["expected"],
        "observed_partitions": cmp["observed_terminal"],
        "missing": cmp["missing"],
        "unexpected": cmp["unexpected"],
        "duplicates": cmp["duplicates"],
        "stale": cmp["stale"],
        "must_prove_unproven": must_prove_unproven,
        "valid": valid,
    }


def check_fanin(flow: dict) -> dict:
    """Top-level release fan-in. `flow` carries the joined evidence:
      candidate: {verif_candidate_id, rtl_candidate_id}
      profile: {profile_id, formal_required(bool), requires_tests(bool)}
      plan: {plan_id, expected_job_ids, expected_partitions, must_prove_ids, property_set_id}
      stages: {contract,env,dynamic,formal,coverage} -> {status, candidate:{...}, provenance:{...}}
      job_results: [...]; formal_results: [...]
      coverage: {clean(bool)}; requirement_closure: {valid(bool)}
      waivers: {valid(bool), external_only(bool)}
    Mirrors synth_fanin.check_fanin's {valid, checks, reasons, summary}."""
    checks: dict[str, dict] = {}
    reasons: list[str] = []

    def add(name, ok, detail):
        checks[name] = {"pass": bool(ok), "detail": detail}
        if not ok:
            reasons.append(f"{name}: {detail}")

    cand = flow.get("candidate", {}) or {}
    profile = flow.get("profile", {}) or {}
    plan = flow.get("plan", {}) or {}
    stages = flow.get("stages", {}) or {}
    verif_cid = cand.get("verif_candidate_id")
    rtl_cid = cand.get("rtl_candidate_id")

    # 1. stage presence (contract/env/dynamic/coverage always; formal only if required)
    required_stages = ["contract", "env", "dynamic", "coverage"]
    if profile.get("formal_required") is True:
        required_stages.append("formal")
    missing_stages = [s for s in required_stages if s not in stages]
    add("all_stages_present", not missing_stages,
        f"missing: {missing_stages}" if missing_stages else f"{required_stages} present")

    # 2. all present stages passed (no partial/stale/unknown)
    bad = [f"{s}={stages[s].get('status')}" for s in stages
           if stages[s].get("status") != "passed"]
    add("all_stages_passed_no_partial", not bad,
        f"non-passed: {bad}" if bad else "every stage passed")

    # 3/4. candidate identity agreement across stages
    vc_mismatch = [f"{s}={stages[s].get('candidate', {}).get('verif_candidate_id')}"
                   for s in stages
                   if stages[s].get("candidate", {}).get("verif_candidate_id") not in (None, verif_cid)]
    add("verif_candidate_id_agreement", verif_cid is not None and not vc_mismatch,
        f"flow={verif_cid}; mismatched: {vc_mismatch}" if vc_mismatch else f"all at {verif_cid}")
    rc_mismatch = [f"{s}={stages[s].get('candidate', {}).get('rtl_candidate_id')}"
                   for s in stages
                   if stages[s].get("candidate", {}).get("rtl_candidate_id") not in (None, rtl_cid)]
    add("rtl_candidate_id_agreement", rtl_cid is not None and not rc_mismatch,
        f"flow={rtl_cid}; mismatched: {rc_mismatch}" if rc_mismatch else f"all at {rtl_cid}")

    # 5. profile_id + plan_id agreement across stage provenance
    pid = profile.get("profile_id")
    pid_mismatch = [f"{s}={stages[s].get('provenance', {}).get('profile_id')}"
                    for s in stages
                    if stages[s].get("provenance", {}).get("profile_id") not in (None, pid)]
    add("profile_id_agreement", pid is not None and not pid_mismatch,
        f"flow={pid}; mismatched: {pid_mismatch}" if pid_mismatch else f"all at {pid}")
    plan_id = plan.get("plan_id")
    plan_mismatch = [f"{s}={stages[s].get('provenance', {}).get('plan_id')}"
                     for s in stages
                     if stages[s].get("provenance", {}).get("plan_id") not in (None, plan_id)]
    add("plan_id_agreement", plan_id is not None and not plan_mismatch,
        f"flow={plan_id}; mismatched: {plan_mismatch}" if plan_mismatch else f"all at {plan_id}")

    # 6. expected set is non-empty when the profile requires tests (all([]) must NOT pass)
    expected_jobs = plan.get("expected_job_ids", []) or []
    requires_tests = profile.get("requires_tests", True)
    add("expected_test_set_nonempty", not (requires_tests and len(expected_jobs) == 0),
        "profile requires tests but the compiled plan's expected job set is EMPTY — "
        "contract failure, not a vacuous pass" if (requires_tests and not expected_jobs)
        else f"{len(expected_jobs)} expected job(s)")

    # 7. dynamic fan-in exact set comparison
    dyn = build_dynamic_fanin(expected_jobs, flow.get("job_results", []) or [], verif_cid)
    add("dynamic_fanin_valid", dyn["valid"],
        f"missing={dyn['missing']} unexpected={dyn['unexpected']} "
        f"duplicates={dyn['duplicates']} stale={dyn['stale']}")

    # 8. every observed dynamic job actually passed
    non_pass = [j.get("job_id") for j in (flow.get("job_results", []) or [])
                if j.get("test_verdict") != "pass"]
    add("dynamic_jobs_all_pass", not non_pass,
        f"non-pass verdicts: {non_pass}" if non_pass else "all dynamic jobs test_verdict=pass")

    # 9. formal fan-in (only gated when formal required)
    fml = build_formal_fanin(plan.get("expected_partitions", []) or [],
                             plan.get("must_prove_ids", []) or [],
                             flow.get("formal_results", []) or [], verif_cid,
                             plan.get("property_set_id"))
    if profile.get("formal_required") is True:
        add("formal_fanin_valid", fml["valid"],
            f"missing={fml['missing']} unexpected={fml['unexpected']} "
            f"duplicates={fml['duplicates']} stale={fml['stale']}")
        add("must_prove_complete", not fml["must_prove_unproven"],
            f"unproven must-prove: {fml['must_prove_unproven']}" if fml["must_prove_unproven"]
            else "every must-prove property proven")
    else:
        add("formal_fanin_valid", True, "formal not required by profile")
        add("must_prove_complete", True, "formal not required by profile")

    # 10. coverage targets met per backend (delegated to coverage_ledger upstream)
    add("coverage_targets_met_per_backend", flow.get("coverage", {}).get("clean") is True,
        "coverage ledger clean (per-backend targets met, no unknown/below-target)"
        if flow.get("coverage", {}).get("clean") is True else "coverage ledger not clean")

    # 11. requirement closure complete
    add("requirement_closure_complete", flow.get("requirement_closure", {}).get("valid") is True,
        "all requirements closed (8-state)"
        if flow.get("requirement_closure", {}).get("valid") is True else "requirement closure incomplete")

    # 12. waivers external-only + valid
    wv = flow.get("waivers", {}) or {}
    add("waiver_ledger_external_only", wv.get("valid", True) is True and wv.get("external_only", True) is True,
        "waivers ledger-backed + valid" if (wv.get("valid", True) and wv.get("external_only", True))
        else "waiver set rejected or self-authorized")

    passed = sum(1 for c in checks.values() if c["pass"])
    return {
        "valid": len(reasons) == 0,
        "checks": checks,
        "reasons": reasons,
        "dynamic_fanin": dyn,
        "formal_fanin": fml,
        "summary": f"{passed}/{len(checks)} fan-in checks passed",
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Dependency-aware verification fan-in validator (exact set comparison).")
    ap.add_argument("--flow-json", required=True, help="joined flow evidence dict")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    flow = json.loads(Path(args.flow_json).read_text())
    r = check_fanin(flow)
    print(json.dumps(r, indent=2 if args.pretty else None))
    return 0 if r["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
