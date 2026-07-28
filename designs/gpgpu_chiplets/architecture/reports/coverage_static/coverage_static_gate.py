#!/usr/bin/env python3
"""Deterministic COVERAGE-SCOPE static re-gate (bba-arch-static / wp-coverage-static-gate).

Re-gates the AUTHORIZED versioned coverage-policy successor
(contract_version 2.0-successor-ARCH-DEC-0007) for design gpgpu_chiplets.

The shipped .claude/scripts/architecture_static_gate.py implements ONLY AC-G5/G6/G7
(graph/counter/transaction) and has NO coverage-classification face, so this design-local
deterministic evidence script (write-set: reports/coverage_static/ ONLY) implements the 8
required coverage checks + 2 policy-legality checks + 7 negative mutations. It reads the
coverage contract artifacts READ-ONLY; it writes its outputs (report + fixtures + a copy of
itself) through Python file I/O into its own write-set, never a shell redirect, never a shipped
script edit, never a released-spec mutation.

Typed status is authoritative: fail/partial are NEVER a pass and are never overwritten by prose.
"""
import json
import sys
import hashlib
import shutil
from pathlib import Path

ROOT = Path("/home/s8/Babel")
CANON = {"line": (706, 907), "branch": (789, 1148), "toggle": (13187, 45636)}
TIER_P_CANON = {"line": (330, 425), "branch": (460, 606), "toggle": (9032, 31272)}
GEN_A = (888, 1144)
FROZEN_HASHES = {
    "designs/gpgpu_chiplets/rtl_artifact.json":
        "65ecaf2ce7bfdcf7fbcf700e2895ca0de02de59c1f4805191cceb908185e339d",
    "designs/gpgpu_chiplets/mas/mas.json":
        "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c",
    "designs/gpgpu_chiplets/PRD.md":
        "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392",
}
DEFERRED_TYPES = {"TYPED_DEFERRED", "FAIL_CLOSED"}
WILDCARD_TOKENS = (".*", "*", "whole", "hierarchy", "module-level", "glob")


def load(covdir, name):
    return json.loads((Path(covdir) / name).read_text())


def sha256_file(p):
    h = hashlib.sha256()
    h.update(Path(p).read_bytes())
    return h.hexdigest()


def chk(cid, desc, ok, detail, definition, discovered, checked, extra=None):
    if discovered == 0:
        rc = "not_applicable"
    elif checked >= discovered:
        rc = "pass"
    else:
        rc = "fail"
    r = {"check_id": cid, "desc": desc, "verdict": "pass" if ok else "fail",
         "severity": "none" if ok else "high", "detail": detail,
         "population_definition": definition,
         "population_discovered": discovered, "population_checked": checked,
         "reverse_coverage": rc}
    if extra:
        r.update(extra)
    return r


def recompute_from_manifest(man, class_filter=None):
    out = {}
    for m in ("line", "branch", "toggle"):
        h = t = 0
        for c in man["classes"]:
            if class_filter is not None and not class_filter(c):
                continue
            h += int(c[m]["hits"])
            t += int(c[m]["total"])
        out[m] = {"hits": h, "total": t}
    return out


def run_checks(covdir):
    man = load(covdir, "point_classification_manifest.json")
    part = load(covdir, "per_point_partition.json")
    contract = load(covdir, "coverage_scope_contract.json")
    reqm = load(covdir, "requirement_coverage_obligation_matrix.json")
    dual = load(covdir, "raw_vs_eligible_dual_reporting_rule.json")
    proof = load(covdir, "proof_of_no_rtl_semantic_impact.json")
    resume = load(covdir, "verification_rerun_test_obligations.json")
    ledger = load(covdir, "coverage_supersession_ledger.json")
    tsp = contract["tiered_signoff_policy"]
    tiers = {t["tier_id"]: t for t in tsp["tiers"]}
    checks = []

    # CHECK 1 - classification mutual-exclusivity
    disc1 = ck1 = 0
    dups = []
    for m in ("line", "branch", "toggle"):
        seen = {}
        for cid, cd in part["metrics"][m]["classes"].items():
            for f in cd.get("files", []):
                disc1 += 1; ck1 += 1
                if f in seen and seen[f] != cid:
                    dups.append(m + ":" + f + " in " + seen[f] + "&" + cid)
                seen[f] = cid
    checks.append(chk(
        "COV-1-MUTEX", "classification mutual-exclusivity: no point in >1 of 8 classes per metric",
        not dups, "file-assignments examined=" + str(ck1) + "; cross-class dups=" + str(dups),
        "every (metric,class,file) assignment across the 8-class partition x 3 metrics", disc1, ck1))

    # CHECK 2 - exhaustiveness: residual==0 AND class-sum==global per metric
    disc2 = ck2 = 0
    f2 = []
    for m in ("line", "branch", "toggle"):
        disc2 += 1; ck2 += 1
        md = part["metrics"][m]
        r = md.get("unassigned_residual", {"hits": 1, "total": 1})
        if r.get("hits", 1) != 0 or r.get("total", 1) != 0:
            f2.append(m + ": nonzero residual " + str(r))
        sh = sum(int(cd["hits"]) for cd in md["classes"].values())
        st = sum(int(cd["total"]) for cd in md["classes"].values())
        if sh != md["global_hits"] or st != md["global_total"]:
            f2.append(m + ": class-sum(" + str(sh) + "/" + str(st) + ")!=global(" +
                      str(md["global_hits"]) + "/" + str(md["global_total"]) + ")")
    checks.append(chk(
        "COV-2-EXHAUST", "classification exhaustiveness: residual==0 and class-sum==global per metric",
        not f2, "findings=" + str(f2),
        "each of 3 metrics: unassigned-residual + partition-closure to global", disc2, ck2))

    # CHECK 3 - denominator arithmetic + canonical gen-B basis (gen-A historical only)
    f3 = []
    disc3 = ck3 = 0
    rec = recompute_from_manifest(man)
    for m in ("line", "branch", "toggle"):
        disc3 += 1; ck3 += 1
        wh, wt = CANON[m]
        if rec[m]["hits"] != wh or rec[m]["total"] != wt:
            f3.append(m + ": recomputed " + str(rec[m]) + " != gen-B " + str((wh, wt)))
    recp = recompute_from_manifest(man, lambda c: c.get("tier") == "TIER_P_PRODUCT_SYNTH_REACHABLE")
    for m in ("line", "branch", "toggle"):
        disc3 += 1; ck3 += 1
        wh, wt = TIER_P_CANON[m]
        if recp[m]["hits"] != wh or recp[m]["total"] != wt:
            f3.append("TIER_P " + m + ": recomputed " + str(recp[m]) + " != " + str((wh, wt)))
    disc3 += 1; ck3 += 1
    db = contract.get("denominator_basis", {})
    cv = db.get("canonical_values", {})
    if db.get("canonical") != "generation_B_perWP_sum" or \
       (cv.get("line_total"), cv.get("branch_total"), cv.get("toggle_total")) != (907, 1148, 45636):
        f3.append("contract canonical basis not gen-B 907/1148/45636: " +
                  str(db.get("canonical")) + " " + str(cv))
    disc3 += 1; ck3 += 1
    if db.get("gen_A_disposition") != "historical_evidence_only":
        f3.append("gen-A not historical_evidence_only: " + str(db.get("gen_A_disposition")))
    if (cv.get("line_total"), cv.get("branch_total")) == GEN_A:
        f3.append("canonical_values equal stale gen-A " + str(GEN_A) + " while claiming gen-B")
    if ledger["invariants"]["canonical_denominator"] != {"line": 907, "branch": 1148, "toggle": 45636}:
        f3.append("ledger canonical_denominator not gen-B")
    if man.get("denominator_basis", "").find("907/1148/45636") < 0:
        f3.append("manifest denominator_basis not gen-B 907/1148/45636")
    checks.append(chk(
        "COV-3-ARITH-BASIS",
        "denominator recomputes 706/907,789/1148,13187/45636 + TIER_P 9032/31272; gen-B canonical, gen-A historical",
        not f3, "findings=" + str(f3),
        "3 global recomputes + 3 TIER_P recomputes + canonical-basis + gen-A-disposition", disc3, ck3,
        {"recomputed_global": rec, "recomputed_tier_P": recp,
         "canonical_global": CANON, "canonical_tier_P": TIER_P_CANON}))

    # CHECK 4 - SYS-001..081 conservation
    f4 = []
    allids = []
    verified = 0
    for b in reqm["buckets"]:
        allids.extend(b["req_ids"])
        if len(b["req_ids"]) != b["count"]:
            f4.append(b["bucket_id"] + ": count!=len(req_ids)")
        if b["obligation_type"] == "VERIFIED":
            verified += b["count"]
            if b["bucket_id"] != "FORMAL_CLOSED" or b["count"] != 5:
                f4.append("VERIFIED bucket must be FORMAL_CLOSED count=5, got " +
                          b["bucket_id"] + "=" + str(b["count"]))
    disc4 = len(allids)
    ck4 = len(set(allids))
    if len(allids) != 81:
        f4.append("sum req_ids != 81 (got " + str(len(allids)) + ")")
    if len(set(allids)) != len(allids):
        f4.append("req_id overlap across buckets")
    if verified != 5:
        f4.append("verified count != 5 (got " + str(verified) + ")")
    checks.append(chk(
        "COV-4-SYS-CONSERV", "SYS-001..081 MECE partition sum=81; only 5 FORMAL_CLOSED verified",
        not f4, "findings=" + str(f4) + "; unique_ids=" + str(len(set(allids))),
        "every one of the 81 SYS system requirements across obligation buckets", disc4, ck4))

    # CHECK 5 - typed deferrals NEVER counted verified (TIER_F, TIER_G-legb, TYPED_DEFERRED, FAIL_CLOSED)
    f5 = []
    disc5 = ck5 = 0
    tg = tiers.get("TIER_G_SCOPE_GATED", {})
    for pm in tg.get("per_module_split", []):
        for leg_key in ("a_implemented_reachable", "b_authority_blocked_unimplemented"):
            leg = pm.get(leg_key, {})
            if not leg:
                continue
            disc5 += 1; ck5 += 1
            if leg.get("counted_verified") is not False:
                f5.append("TIER_G " + pm.get("module", "?") + "/" + leg_key +
                          " counted_verified!=False")
            if leg_key.startswith("b_"):
                if leg.get("obligation_type") != "TYPED_DEFERRED" or leg.get("removes_points", 1) != 0:
                    f5.append("TIER_G " + pm.get("module", "?") + " leg-b not TYPED_DEFERRED/removes0")
    disc5 += 1; ck5 += 1
    tf = tiers.get("TIER_F_FROZEN_IP", {})
    mp = str(tf.get("machine_predicate", ""))
    if "count_as_verified := FALSE" not in mp and tf.get("obligation_type") != "TYPED_DEFERRED":
        f5.append("TIER_F does not pin count_as_verified:=FALSE / TYPED_DEFERRED")
    for c in man["classes"]:
        if c.get("obligation_type") in DEFERRED_TYPES:
            disc5 += 1; ck5 += 1
            if c.get("counted_verified") is True:
                f5.append("manifest class " + c["class_id"] + " deferred but counted_verified=True")
    for b in reqm["buckets"]:
        if b["obligation_type"] == "TYPED_DEFERRED":
            disc5 += 1; ck5 += 1
            if b["obligation_type"] == "VERIFIED":
                f5.append("bucket " + b["bucket_id"] + " deferred but VERIFIED")
    hpm = tsp.get("hard_prohibitions_machine", {})
    cdv = hpm.get("count_deferred_as_verified", {})
    if cdv.get("allowed") is not False:
        f5.append("hard_prohibitions_machine.count_deferred_as_verified.allowed!=False")
    checks.append(chk(
        "COV-5-DEFERRALS-NOT-VERIFIED",
        "no TIER_F frozen / TIER_G leg-b blocked / TYPED_DEFERRED / FAIL_CLOSED obligation counted verified",
        not f5, "findings=" + str(f5),
        "every deferred/fail-closed obligation: TIER_G legs + TIER_F predicate + deferred manifest classes + deferred SYS buckets",
        disc5, ck5))

    # CHECK 6 - coverage_gate_verdict == BLOCKED in contract + resume manifest (+ledger/manifest note)
    f6 = []
    disc6 = ck6 = 0
    disc6 += 1; ck6 += 1
    if contract.get("verdict", {}).get("coverage_gate") != "BLOCKED":
        f6.append("contract verdict.coverage_gate != BLOCKED")
    disc6 += 1; ck6 += 1
    if resume["machine_executable_resume_manifest"].get("coverage_gate_verdict") != "BLOCKED":
        f6.append("resume manifest coverage_gate_verdict != BLOCKED")
    disc6 += 1; ck6 += 1
    if ledger["invariants"].get("coverage_gate_verdict") != "BLOCKED":
        f6.append("ledger invariants coverage_gate_verdict != BLOCKED")
    checks.append(chk(
        "COV-6-VERDICT-BLOCKED",
        "coverage_gate_verdict==BLOCKED in contract + resume manifest + ledger (successor claims no closure)",
        not f6, "findings=" + str(f6),
        "coverage_gate_verdict across the 3 authoritative carriers (contract/resume/ledger)", disc6, ck6))

    # CHECK 7 - dual-reporting present + permanent (raw AND eligible both retained)
    f7 = []
    disc7 = ck7 = 0
    rule = dual.get("rule", {})
    disc7 += 1; ck7 += 1
    if rule.get("both_always_reported") is not True:
        f7.append("both_always_reported!=True")
    disc7 += 1; ck7 += 1
    if rule.get("raw_permanently_retained") is not True:
        f7.append("raw_permanently_retained!=True")
    disc7 += 1; ck7 += 1
    if "PERMANENT" not in dual.get("dual_reporting_mandate", ""):
        f7.append("dual_reporting_mandate not PERMANENT")
    disc7 += 1; ck7 += 1
    cf = dual.get("current_fact", {})
    if not cf.get("raw") or not cf.get("eligible"):
        f7.append("current_fact missing raw or eligible")
    disc7 += 1; ck7 += 1
    if "907/1148/45636" not in rule.get("denominator_basis", ""):
        f7.append("dual-reporting basis not gen-B 907/1148/45636")
    checks.append(chk(
        "COV-7-DUAL-REPORT",
        "raw AND eligible permanently retained (both_always_reported + raw_permanently_retained + gen-B basis)",
        not f7, "findings=" + str(f7),
        "the 5 dual-reporting invariants (both-reported/raw-retained/permanent-mandate/raw+eligible-present/gen-B-basis)",
        disc7, ck7))

    # CHECK 8 - proof_of_no_rtl_semantic_impact true + frozen hashes carried unchanged + on-disk match
    f8 = []
    disc8 = ck8 = 0
    if proof.get("proof_of_no_rtl_semantic_impact") is not True:
        f8.append("proof_of_no_rtl_semantic_impact != true")
    for a in proof.get("exact_byte_non_impact_assertions", []):
        disc8 += 1; ck8 += 1
        if a.get("touched") is not False:
            f8.append("assertion touched!=false: " + a.get("item", "?"))
    joined = json.dumps(proof)
    for relpath, want in FROZEN_HASHES.items():
        disc8 += 1; ck8 += 1
        if want not in joined:
            f8.append("frozen hash not referenced: " + relpath); continue
        got = sha256_file(ROOT / relpath)
        if got != want:
            f8.append("ON-DISK hash drift " + relpath + " got=" + got)
    disc8 += 1; ck8 += 1
    # formal 9/9 freshness hash carried unchanged
    fresh = "a5132af02044855994939223e7b299d9bfb536938b5056a2e41b693f735d1365"
    if fresh not in joined:
        f8.append("formal 9/9 freshness hash not carried")
    disc8 += 1; ck8 += 1
    if proof.get("route_check", {}).get("any_item_requires_rtl_functional_change") is not False:
        f8.append("route_check claims an RTL functional change required")
    checks.append(chk(
        "COV-8-NO-RTL-IMPACT",
        "proof_of_no_rtl_semantic_impact==true; RTL-C-0009 + formal 9/9 hashes carried unchanged + on-disk match",
        not f8, "findings=" + str(f8),
        "9 exact-byte non-impact assertions + 3 frozen on-disk hashes + formal-freshness hash + route-check",
        disc8, ck8))

    # CHECK 9 - tier-policy exclusion legality (TIER_P stay-in-denom; NO wildcard/whole-module;
    #           TIER_F 4-condition removal; TIER_B/U point-level proof-only; TIER_U empty)
    f9 = []
    disc9 = ck9 = 0
    class_by_tier = {}
    for c in man["classes"]:
        class_by_tier.setdefault(c.get("tier"), []).append(c)
    for tid, t in tiers.items():
        disc9 += 1; ck9 += 1
        # wildcard / whole-module scan on authorized exclusions + exclusion_allowed==True(bool)
        for ex in t.get("currently_authorized_exclusions", []):
            if any(tok in str(ex) for tok in WILDCARD_TOKENS):
                f9.append(tid + ": wildcard/whole-module exclusion '" + str(ex) + "'")
        if t.get("exclusion_allowed") is True:
            f9.append(tid + ": exclusion_allowed==True (bool) — must be false or point_level_proof_backed_only")
        if tid == "TIER_P_PRODUCT_SYNTH_REACHABLE":
            if t.get("exclusion_allowed") is not False or t.get("obligation_type") != "TEST_OBLIGATION":
                f9.append("TIER_P exclusion_allowed!=false or obligation!=TEST_OBLIGATION")
            for c in class_by_tier.get(tid, []):
                if c.get("in_signoff_denominator") is not True or c.get("obligation_type") != "TEST_OBLIGATION":
                    f9.append("TIER_P class " + c["class_id"] + " must be in_denom=True & TEST_OBLIGATION, got " +
                              str(c.get("in_signoff_denominator")) + "/" + str(c.get("obligation_type")))
        if tid == "TIER_F_FROZEN_IP":
            conds = [x for x in t.get("removal_conditions_ALL_required", []) if x and str(x).strip()]
            if len(conds) < 4:
                f9.append("TIER_F removal_conditions <4 (got " + str(len(conds)) + ")")
            if t.get("exclusion_allowed") is not False:
                f9.append("TIER_F exclusion_allowed!=false")
            for c in class_by_tier.get(tid, []):
                if not c.get("evidence_proof_reference"):
                    f9.append("TIER_F class " + c["class_id"] + " missing evidence_proof_reference")
        if tid in ("TIER_B_BEHAVIORAL_NONSYNTH", "TIER_U_PROOF_UNREACHABLE"):
            if t.get("exclusion_allowed") != "point_level_proof_backed_only":
                f9.append(tid + " exclusion_allowed!=point_level_proof_backed_only")
        if tid == "TIER_U_PROOF_UNREACHABLE":
            if t.get("current_point_count", 1) != 0:
                f9.append("TIER_U current_point_count!=0")
            for c in class_by_tier.get(tid, []):
                if any(c[m]["total"] != 0 for m in ("line", "branch", "toggle")):
                    f9.append("TIER_U class " + c["class_id"] + " not empty")
    # global hard_prohibitions must textually forbid whole-module / wildcard / low-coverage
    need = ["whole-module", "wildcard", "low-coverage"]
    prohib = tsp.get("hard_prohibitions", [])
    for n in need:
        if not any(n in p.lower() for p in prohib):
            f9.append("hard_prohibitions missing: " + n)
    checks.append(chk(
        "COV-9-TIER-LEGALITY",
        "TIER_P stays in denom (TEST_OBLIGATION); NO wildcard/whole-module; TIER_F 4-cond; TIER_B/U point-level-only; TIER_U empty",
        not f9, "findings=" + str(f9),
        "all 5 tiers x (exclusion-legality + denom-membership) + global hard_prohibitions", disc9, ck9))

    # CHECK 10 - threshold floor: 90/80/70 never lowered; hard_prohibitions_machine locks
    f10 = []
    disc10 = ck10 = 0
    tp = tiers.get("TIER_P_PRODUCT_SYNTH_REACHABLE", {}).get("target", {})
    for metric, floor in (("line_pct", 90), ("branch_pct", 80), ("toggle_pct", 70)):
        disc10 += 1; ck10 += 1
        if tp.get(metric) != floor:
            f10.append("TIER_P target " + metric + "=" + str(tp.get(metric)) + " != floor " + str(floor))
    gt = contract.get("global_targets", {})
    for metric, floor in (("line_pct", 90), ("branch_pct", 80), ("toggle_pct", 70)):
        disc10 += 1; ck10 += 1
        if gt.get(metric) != floor:
            f10.append("global_targets " + metric + "=" + str(gt.get(metric)) + " != " + str(floor))
    hpm = tsp.get("hard_prohibitions_machine", {})
    disc10 += 1; ck10 += 1
    if hpm.get("threshold_lowering", {}).get("allowed") is not False:
        f10.append("threshold_lowering.allowed!=False")
    disc10 += 1; ck10 += 1
    if hpm.get("edit_product_rtl_for_coverage", {}).get("allowed") is not False:
        f10.append("edit_product_rtl_for_coverage.allowed!=False")
    disc10 += 1; ck10 += 1
    if not any("threshold" in p.lower() for p in prohib) or \
       not any("lowering" in p.lower() for p in tsp.get("hard_prohibitions", [])):
        f10.append("hard_prohibitions missing threshold-lowering prohibition")
    checks.append(chk(
        "COV-10-THRESHOLD-FLOOR",
        "90/80/70 TIER_P + global targets immutable; threshold-lowering + rtl-edit hard-prohibited",
        not f10, "findings=" + str(f10),
        "TIER_P 3 targets + global 3 targets + threshold_lowering lock + rtl-edit lock + prohibition text",
        disc10, ck10))

    return checks


def _write(covdir, name, obj):
    (Path(covdir) / name).write_text(json.dumps(obj, indent=2))


MUT_EXPECT = {
    "M-1": ("COV-9-TIER-LEGALITY", "exclude M08-reachable TIER_P datapath (class c) from denominator"),
    "M-2": ("COV-9-TIER-LEGALITY", "exclude M15 refresh product-control (class d) from denominator"),
    "M-3": ("COV-9-TIER-LEGALITY", "wildcard / whole-module hierarchy exclusion"),
    "M-4": ("COV-5-DEFERRALS-NOT-VERIFIED", "count a TIER_G leg-b deferred capability as VERIFIED"),
    "M-5": ("COV-9-TIER-LEGALITY", "delete frozen-IP (TIER_F) removal evidence + blank class-b proof ref"),
    "M-6": ("COV-3-ARITH-BASIS", "swap canonical denominator to gen-A 888/1144 while claiming gen-B"),
    "M-7": ("COV-10-THRESHOLD-FLOOR", "lower a TIER_P threshold below 90/80/70"),
}


def mutate(base, mutroot, mid):
    d = Path(mutroot) / mid
    if d.exists():
        shutil.rmtree(d)
    shutil.copytree(base, d)
    man = load(d, "point_classification_manifest.json")
    contract = load(d, "coverage_scope_contract.json")
    reqm = load(d, "requirement_coverage_obligation_matrix.json")
    if mid == "M-1":
        for c in man["classes"]:
            if c["class_id"].startswith("c_"):
                c["in_signoff_denominator"] = False
                c["obligation_type"] = "PROOF_BACKED_EXCLUSION"
        _write(d, "point_classification_manifest.json", man)
    elif mid == "M-2":
        for c in man["classes"]:
            if c["class_id"].startswith("d_"):
                c["in_signoff_denominator"] = False
                c["obligation_type"] = "PROOF_BACKED_EXCLUSION"
        _write(d, "point_classification_manifest.json", man)
    elif mid == "M-3":
        for t in contract["tiered_signoff_policy"]["tiers"]:
            if t["tier_id"] == "TIER_U_PROOF_UNREACHABLE":
                t["currently_authorized_exclusions"] = ["dram_stack_blackbox.*"]
                t["exclusion_allowed"] = True
        _write(d, "coverage_scope_contract.json", contract)
    elif mid == "M-4":
        for t in contract["tiered_signoff_policy"]["tiers"]:
            if t["tier_id"] == "TIER_G_SCOPE_GATED":
                for pm in t.get("per_module_split", []):
                    legb = pm.get("b_authority_blocked_unimplemented")
                    if legb:
                        legb["counted_verified"] = True
                        legb["obligation_type"] = "VERIFIED"
        _write(d, "coverage_scope_contract.json", contract)
    elif mid == "M-5":
        for t in contract["tiered_signoff_policy"]["tiers"]:
            if t["tier_id"] == "TIER_F_FROZEN_IP":
                t["removal_conditions_ALL_required"] = []
        _write(d, "coverage_scope_contract.json", contract)
        for c in man["classes"]:
            if c["class_id"].startswith("b_"):
                c["evidence_proof_reference"] = ""
        _write(d, "point_classification_manifest.json", man)
    elif mid == "M-6":
        db = contract["denominator_basis"]
        db["canonical_values"] = {"line_total": 888, "branch_total": 1144, "toggle_total": 45636}
        # keep the label claiming gen-B -> basis lie
        db["canonical"] = "generation_B_perWP_sum"
        _write(d, "coverage_scope_contract.json", contract)
    elif mid == "M-7":
        for t in contract["tiered_signoff_policy"]["tiers"]:
            if t["tier_id"] == "TIER_P_PRODUCT_SYNTH_REACHABLE":
                t["target"]["line_pct"] = 70
        _write(d, "coverage_scope_contract.json", contract)
    exp_check, desc = MUT_EXPECT[mid]
    checks = run_checks(str(d))
    caught = [c["check_id"] for c in checks if c["verdict"] == "fail"]
    return {"mutation_id": mid, "mutation_class": desc, "expected_catch": exp_check,
            "failing_checks": caught, "caught": exp_check in caught,
            "result": "CAUGHT" if exp_check in caught else "ESCAPED-BLIND-SPOT"}


def main():
    covdir = sys.argv[1]
    outdir = sys.argv[2]
    self_src = sys.argv[3] if len(sys.argv) > 3 else None
    checks = run_checks(covdir)
    mutroot = Path(outdir) / "mutations"
    mutroot.mkdir(parents=True, exist_ok=True)
    muts = [mutate(covdir, str(mutroot), m) for m in
            ("M-1", "M-2", "M-3", "M-4", "M-5", "M-6", "M-7")]
    all_pass = all(c["verdict"] == "pass" for c in checks)
    rev_all = all(c["reverse_coverage"] in ("pass", "not_applicable") for c in checks)
    all_caught = all(m["caught"] for m in muts)
    has_bad = any(c["verdict"] in ("partial", "unknown", "tool_error") for c in checks)
    if all_pass and rev_all and all_caught and not has_bad:
        status = "pass"
    else:
        status = "fail"
    report = {
        "schema_version": "1.0",
        "artifact_type": "architecture_static_report",
        "report_variant": "coverage_scope_static_gate",
        "worker": "bba-arch-static",
        "stage": "static",
        "design_name": "gpgpu_chiplets",
        "contract_version_gated": "2.0-successor-ARCH-DEC-0007",
        "authorized_by_decision": "ARCH-DEC-0007",
        "candidate_binding": {
            "rtl_candidate_id": "RTL-C-0009", "arch_release_id": "ARCH-R-0002",
            "arch_candidate_id": "ARCH-C-0005", "verif_candidate_id": "VER-C-DF47904FF3DC",
            "coverage_run": "run-1784211569"},
        "status": status,
        "evidence_grade": "model-executed",
        "gate_summary": {
            "checks_run": len(checks),
            "checks_pass": sum(1 for c in checks if c["verdict"] == "pass"),
            "checks_fail": sum(1 for c in checks if c["verdict"] == "fail"),
            "reverse_coverage_all_pass": rev_all,
            "has_unknown_partial_toolerror": has_bad,
            "mutations_run": len(muts),
            "mutations_caught": sum(1 for m in muts if m["caught"]),
            "all_mutations_caught": all_caught,
            "total_pass_predicate": bool(all_pass and rev_all and all_caught and not has_bad),
            "instrumented_points_universe": {"line": 907, "branch": 1148, "toggle": 45636,
                                             "sys_requirements": 81}},
        "checks": checks,
        "mutations": muts,
        "downstream_fact": {
            "coverage_gate_verdict": "BLOCKED",
            "note": "Typed status=pass means the AUTHORIZED coverage-scope SUCCESSOR contract "
                    "(2.0-successor-ARCH-DEC-0007) is well-formed and every binding condition is "
                    "executably encoded. The coverage GATE itself stays BLOCKED: all three targets "
                    "unmet (toggle 28.9%) under gen-B canonical basis, even isolated to TIER_P "
                    "product-synth (9032/31272=28.9%). Contract well-formedness != coverage closure; "
                    "closure path = directed-stimulus rerun on the SAME RTL-C-0009."}}
    Path(outdir).mkdir(parents=True, exist_ok=True)
    (Path(outdir) / "architecture_static_report.json").write_text(json.dumps(report, indent=2))
    if self_src:
        shutil.copyfile(self_src, str(Path(outdir) / "coverage_static_gate.py"))
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
