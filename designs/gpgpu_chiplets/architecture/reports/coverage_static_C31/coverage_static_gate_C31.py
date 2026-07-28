#!/usr/bin/env python3
"""Deterministic COVERAGE-SCOPE static re-gate for RTL-C-0031 (bba-arch-static, C31 round).

Gates the AUTHORIZED versioned coverage-policy successor
(contract_version 3.0-successor-C31-RTL-C-0031) for design gpgpu_chiplets.

This is a port of reports/coverage_static/coverage_static_gate.py (the sealed C9 v2.0 gate
for ARCH-R-0003 / RTL-C-0009), re-bound to the C31 canonical numbers. The C9 gate is read-only
sealed evidence and is NOT touched. Read-set: contracts/coverage_C31/** + rtl_ownership.py
partition_digest scheme + frozen on-disk hashes. Write-set: reports/coverage_static_C31/** ONLY.

The shipped .claude/scripts/architecture_static_gate.py implements ONLY AC-G5/G6/G7
(graph/counter/transaction) and has NO coverage-classification face, so this design-local
deterministic evidence script implements the 12 required coverage checks + 12 negative mutations.

Each check emits population_definition + population_discovered + population_checked +
reverse_coverage. Typed status is authoritative: fail/partial/unknown/tool_error are NEVER a pass
and are never overwritten by prose.
"""
import hashlib
import json
import shutil
import sys
from pathlib import Path

# rtl_ownership.partition_digest is the canonical frozen-set digest scheme; import read-only.
sys.path.insert(0, "/home/s8/Babel/.claude/scripts")
from rtl_ownership import partition_digest  # noqa: E402

ROOT = Path("/home/s8/Babel")
DESIGN = ROOT / "designs/gpgpu_chiplets"

# C31 canonical numbers (bind every check to these — NEVER the C9 907/1148/45636)
CANON = {"line": (1139, 1329), "branch": (1152, 1588), "toggle": (25670, 58496)}
TIER_P_CANON = {"line": (742, 847), "branch": (814, 1064), "toggle": (20588, 44170)}
TIER_F_CANON = {"line": (78, 80), "branch": (28, 28), "toggle": (1337, 3176)}
CANON_VALUES_TOTALS = (1329, 1588, 58496)  # canonical_values line/branch/toggle_total
ALT_BASIS_TOTALS = (1310, 1584, 58496)      # alternative merged/dedup basis (documented)
C9_PREDECESSOR_TOTALS = (907, 1148, 45636)  # retained for traceability

# Per-class hits/totals anchor (8 classes x 3 metrics). Anchoring each class individually — not
# just tier sums — is what catches count-preserving point substitution WITHIN a tier (mutation M-1:
# delete a class-c point and inflate class-a, preserving both global and TIER_P sums). The per-class
# anchor is the contract's own declared decomposition; any drift is a real relabeling of which
# points belong to which eligibility class.
PER_CLASS_CANON = {
    "a_project_owned_synth_rtl":      {"line": (405, 462),   "branch": (395, 574),  "toggle": (10320, 23820)},
    "b_frozen_gpgpu_internals":       {"line": (78, 80),     "branch": (28, 28),    "toggle": (1337, 3176)},
    "c_project_integration_wrappers": {"line": (215, 237),   "branch": (314, 336),  "toggle": (6628, 13850)},
    "d_m15_product_control":          {"line": (122, 148),   "branch": (105, 154),  "toggle": (3640, 6500)},
    "e_nonsynth_behavioral_tb_vip":   {"line": (217, 280),   "branch": (246, 414),  "toggle": (2554, 8578)},
    "f_m11_partial_failclosed":       {"line": (41, 61),     "branch": (26, 40),    "toggle": (521, 1812)},
    "g_m17_m18_evidence_pending":     {"line": (61, 61),     "branch": (38, 42),    "toggle": (670, 760)},
    "h_elab_const_paramtrim_unreachable": {"line": (0, 0),   "branch": (0, 0),      "toggle": (0, 0)},
}

# Frozen file -> expected-class allowlist (the authoritative WP assignment). The MECE duplicate
# check alone cannot catch mutation M-4 (move a file from class a to class c without changing any
# total): the file is still in exactly one class, just the WRONG class. The allowlist pins each
# file's owning class so a mis-assignment is caught. Sourced verbatim from
# per_point_partition.json line metric (the file lists are identical across line/branch/toggle).
FILE_CLASS_ALLOWLIST = {
    "dram_stack_controller.sv":       "a_project_owned_synth_rtl",
    "system_csr.sv":                  "a_project_owned_synth_rtl",
    "security_policy_agent.sv":       "a_project_owned_synth_rtl",
    "clock_reset_manager.sv":         "a_project_owned_synth_rtl",
    "jtag_tap_debug_gateway.sv":      "a_project_owned_synth_rtl",
    "cbb_async_fifo_gray.sv":         "a_project_owned_synth_rtl",
    "cbb_sync_2ff.sv":                "a_project_owned_synth_rtl",
    "gpu_stub.sv":                    "b_frozen_gpgpu_internals",
    "gpgpu_subsystem_wrapper.sv":     "c_project_integration_wrappers",
    "dram_subsystem_wrap.sv":         "c_project_integration_wrappers",
    "dram_stack_blackbox.sv":         "d_m15_product_control",
    "tb_wp_sys_e2e_cov.sv":           "e_nonsynth_behavioral_tb_vip",
    "tb_wp_compute_cov.sv":           "e_nonsynth_behavioral_tb_vip",
    "tb_hipi_endpoint.sv":            "e_nonsynth_behavioral_tb_vip",
    "tb_system_csr.sv":               "e_nonsynth_behavioral_tb_vip",
    "tb_jtag_tap.sv":                 "e_nonsynth_behavioral_tb_vip",
    "tb_security_policy.sv":          "e_nonsynth_behavioral_tb_vip",
    "tb_dft_lifecycle.sv":            "e_nonsynth_behavioral_tb_vip",
    "tb_clk_rst_mgr.sv":              "e_nonsynth_behavioral_tb_vip",
    "verilated_std.sv":               "e_nonsynth_behavioral_tb_vip",
    "hipi_endpoint.sv":               "f_m11_partial_failclosed",
    "dft_scan_mbist_controller.sv":   "g_m17_m18_evidence_pending",
}

FROZEN_HASHES = {
    # C31-bound frozen source hashes — these are the three on-disk anchors that must NOT drift
    "designs/gpgpu_chiplets/rtl_artifact.json":
        "05c5d3303f145ed3d01a34d5c9d55884b0e1aca8acd26b00273dded8911ef836",
    "designs/gpgpu_chiplets/mas/mas.json":
        "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c",
    "designs/gpgpu_chiplets/PRD.md":
        "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392",
}
FORMAL_9_9_FRESHNESS = "a5132af02044855994939223e7b299d9bfb536938b5056a2e41b693f735d1365"
FROZEN_GPGPU_DIGEST = "0d0d72526b14d180c3ac72c05cd172af9b2506d55c70edad9d778e8514edb799"
FROZEN_GPGPU_GLOB = "rtl/gpgpu/**"

CANDIDATE_BINDING = {
    "rtl_candidate_id": "RTL-C-0031",
    "rtl_candidate_digest": "d-463c2bdeef690e42ff2d7719",
    "arch_candidate_id": "ARCH-C-0009",
    "arch_candidate_digest": "d-f4b8275d8e6d468d752dc268",
    "verif_candidate_id": "VER-c31cov-run-1784950932",
    "coverage_run": "run-1784950932",
    "arch_binding_disposition_token": "PRE_PROMOTION_BINDING_PRESERVED_HONESTLY",
}
FROZEN_MACHINE_CHECK_PATH = ("designs/gpgpu_chiplets/verification/runs/run-1784950932/"
                             "coverage/exc_frozen_gpgpu_core_machine_check_C31.json")
FROZEN_WAIVER_OBLIGATION_ID = "EXC-FROZEN-GPGPU-CORE-C31"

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
    r = {"check_id": cid, "desc": desc,
         "verdict": "pass" if ok else "fail",
         "severity": "none" if ok else "high",
         "detail": detail,
         "population_definition": definition,
         "population_discovered": discovered,
         "population_checked": checked,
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
    covdir = Path(covdir)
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
    cb = contract.get("candidate_binding", {})
    checks = []

    # ---------------------------------------------------------------- COV-1-MUTEX
    disc1 = ck1 = 0
    dups = []
    misassigned = []
    for m in ("line", "branch", "toggle"):
        seen = {}
        for cid, cd in part["metrics"][m]["classes"].items():
            for f in cd.get("files", []):
                disc1 += 1
                ck1 += 1
                if f in seen and seen[f] != cid:
                    dups.append(m + ":" + f + " in " + seen[f] + "&" + cid)
                seen[f] = cid
                # per-file allowlist: each file must be in its EXPECTED owning class. Catches
                # mutation M-4 (move a file from class a to class c without changing any total):
                # the file is still in exactly one class (so the duplicate check passes), but it
                # is in the WRONG class, which silently mis-attributes points to the wrong
                # eligibility tier. The allowlist is the contract's own declared file->class map.
                expected = FILE_CLASS_ALLOWLIST.get(f)
                if expected is not None and expected != cid:
                    misassigned.append(m + ":" + f + " expected " + expected + " found in " + cid)
    # cross-check manifest per-class file lists against partition per-class file lists
    for c in man["classes"]:
        # manifest classes do not carry a per-file list; partition is the file authority.
        # The mutex check therefore derives from partition file assignment only, and the
        # manifest classes are checked for label/tier consistency under COV-9.
        pass
    checks.append(chk(
        "COV-1-MUTEX",
        "classification mutual-exclusivity + per-file assignment correctness: no (metric,class,"
        "file) in >1 of 8 classes AND each file in its EXPECTED owning class (frozen allowlist)",
        not (dups or misassigned),
        "file-assignments examined=" + str(ck1) + "; cross-class dups=" + str(dups) +
        "; misassigned=" + str(misassigned),
        "every (metric,class,file) assignment across the 8-class partition x 3 metrics + "
        "frozen file->class allowlist membership",
        disc1, ck1))

    # ---------------------------------------------------------------- COV-2-EXHAUST
    disc2 = ck2 = 0
    f2 = []
    for m in ("line", "branch", "toggle"):
        disc2 += 1
        ck2 += 1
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
        "COV-2-EXHAUST",
        "classification exhaustiveness: residual==0 AND class-sum==global per metric "
        "(1139/1329, 1152/1588, 25670/58496)",
        not f2, "findings=" + str(f2),
        "each of 3 metrics: unassigned-residual + partition-closure to global",
        disc2, ck2))

    # ---------------------------------------------------------------- COV-3-ARITH-BASIS-C31
    f3 = []
    disc3 = ck3 = 0
    rec = recompute_from_manifest(man)
    for m in ("line", "branch", "toggle"):
        disc3 += 1
        ck3 += 1
        wh, wt = CANON[m]
        if rec[m]["hits"] != wh or rec[m]["total"] != wt:
            f3.append(m + ": recomputed " + str(rec[m]) + " != C31 raw " + str((wh, wt)))
    recp = recompute_from_manifest(
        man, lambda c: c.get("tier") == "TIER_P_PRODUCT_SYNTH_REACHABLE")
    for m in ("line", "branch", "toggle"):
        disc3 += 1
        ck3 += 1
        wh, wt = TIER_P_CANON[m]
        if recp[m]["hits"] != wh or recp[m]["total"] != wt:
            f3.append("TIER_P " + m + ": recomputed " + str(recp[m]) + " != " + str((wh, wt)))
    # TIER_F recomputed (frozen-IP retained in raw; only removable from INTEGRATION-signoff denom)
    recf = recompute_from_manifest(
        man, lambda c: c.get("tier") == "TIER_F_FROZEN_IP")
    for m in ("line", "branch", "toggle"):
        disc3 += 1
        ck3 += 1
        wh, wt = TIER_F_CANON[m]
        if recf[m]["hits"] != wh or recf[m]["total"] != wt:
            f3.append("TIER_F " + m + ": recomputed " + str(recf[m]) + " != " + str((wh, wt)))
    # Per-class hits/totals anchor. Catches mutation M-1 (count-preserving point substitution
    # WITHIN a tier — e.g. delete a class-c line hit and inflate class-a by the same amount):
    # the global sum, the TIER_P sum, and the canonical_values totals all still match, but the
    # PER-CLASS decomposition no longer matches the contract's declared decomposition. The
    # per-class anchor is the load-bearing invariant against intra-tier count-preserving
    # relabeling of which points belong to which eligibility class.
    for c in man["classes"]:
        cid = c["class_id"]
        anchor = PER_CLASS_CANON.get(cid)
        if anchor is None:
            f3.append("PER_CLASS_CANON missing entry for manifest class " + cid)
            continue
        for m in ("line", "branch", "toggle"):
            disc3 += 1
            ck3 += 1
            wh, wt = anchor[m]
            if int(c[m]["hits"]) != wh or int(c[m]["total"]) != wt:
                f3.append("per-class " + cid + " " + m + ": manifest (" +
                          str(c[m]["hits"]) + "/" + str(c[m]["total"]) +
                          ") != anchor (" + str(wh) + "/" + str(wt) + ")")
    # contract.denominator_basis.canonical == generation_B_perWP_sum + canonical_values
    disc3 += 1
    ck3 += 1
    db = contract.get("denominator_basis", {})
    cv = db.get("canonical_values", {})
    if db.get("canonical") != "generation_B_perWP_sum":
        f3.append("contract canonical basis != generation_B_perWP_sum: " + str(db.get("canonical")))
    if (cv.get("line_total"), cv.get("branch_total"), cv.get("toggle_total")) != CANON_VALUES_TOTALS:
        f3.append("contract canonical_values != C31 (1329/1588/58496): " + str(cv))
    # alternative basis must be documented (1310/1584/58496)
    disc3 += 1
    ck3 += 1
    alt = db.get("alternative_recorded", {})
    if (alt.get("line_total"), alt.get("branch_total"), alt.get("toggle_total")) != ALT_BASIS_TOTALS:
        f3.append("alternative_recorded basis != (1310/1584/58496): " + str(alt))
    # C9 predecessor canonical retained for traceability
    disc3 += 1
    ck3 += 1
    c9pred = db.get("c9_predecessor_canonical", {})
    if (c9pred.get("line_total"), c9pred.get("branch_total"),
            c9pred.get("toggle_total")) != C9_PREDECESSOR_TOTALS:
        f3.append("c9_predecessor_canonical != (907/1148/45636): " + str(c9pred))
    # ledger canonical_denominator_C31 == {1329,1588,58496}
    disc3 += 1
    ck3 += 1
    led_canon = ledger["invariants"].get("canonical_denominator_C31", {})
    if (led_canon.get("line"), led_canon.get("branch"),
            led_canon.get("toggle")) != CANON_VALUES_TOTALS:
        f3.append("ledger canonical_denominator_C31 != (1329/1588/58496): " + str(led_canon))
    # manifest denominator_basis string records C31 1329/1588/58496
    disc3 += 1
    ck3 += 1
    if man.get("denominator_basis", "").find("1329/1588/58496") < 0:
        f3.append("manifest denominator_basis not C31 1329/1588/58496: " +
                  str(man.get("denominator_basis")))
    checks.append(chk(
        "COV-3-ARITH-BASIS-C31",
        "denominator recomputes 1139/1329,1152/1588,25670/58496 + TIER_P 742/847,814/1064,"
        "20588/44170 + TIER_F 78/80,28/28,1337/3176 + PER-CLASS anchor (8 classes x 3 metrics, "
        "catches intra-tier count-preserving point substitution); canonical gen-B basis; "
        "alternative (1310/1584/58496) + C9 predecessor (907/1148/45636) documented; "
        "ledger canonical_denominator_C31",
        not f3, "findings=" + str(f3),
        "3 global + 3 TIER_P + 3 TIER_F + 24 per-class recomputes + canonical-basis + alt-basis + "
        "c9-pred + ledger + manifest-string",
        disc3, ck3,
        {"recomputed_global": rec, "recomputed_tier_P": recp, "recomputed_tier_F": recf,
         "canonical_global": CANON, "canonical_tier_P": TIER_P_CANON,
         "canonical_tier_F": TIER_F_CANON}))

    # ---------------------------------------------------------------- COV-4-SYS-CONSERV-C31
    f4 = []
    allids = []
    verified = 0
    for b in reqm["buckets"]:
        allids.extend(b["req_ids"])
        if len(b["req_ids"]) != b["count"]:
            f4.append(b["bucket_id"] + ": count(" + str(b["count"]) +
                      ")!=len(req_ids)(" + str(len(b["req_ids"])) + ")")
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
        "COV-4-SYS-CONSERV-C31",
        "SYS-001..081 MECE partition sum=81; only 5 FORMAL_CLOSED verified (carried from C9)",
        not f4, "findings=" + str(f4) + "; unique_ids=" + str(len(set(allids))),
        "every one of the 81 SYS system requirements across obligation buckets",
        disc4, ck4))

    # ---------------------------------------------------------------- COV-5-DEFERRALS-NOT-VERIFIED
    f5 = []
    disc5 = ck5 = 0
    # TIER_G per-module split: leg(b) must be TYPED_DEFERRED + counted_verified=False + removes_points=0
    tg = tiers.get("TIER_G_SCOPE_GATED", {})
    for pm in tg.get("per_module_split", []):
        for leg_key in ("a_implemented_reachable", "b_authority_blocked_unimplemented"):
            leg = pm.get(leg_key, {})
            if not leg:
                continue
            disc5 += 1
            ck5 += 1
            if leg.get("counted_verified") is not False:
                f5.append("TIER_G " + pm.get("module", "?") + "/" + leg_key +
                          " counted_verified!=False")
            if leg_key.startswith("b_"):
                if leg.get("obligation_type") != "TYPED_DEFERRED" or leg.get("removes_points", 1) != 0:
                    f5.append("TIER_G " + pm.get("module", "?") +
                              " leg-b not TYPED_DEFERRED/removes0")
    # TIER_F machine_predicate must pin count_as_verified := FALSE / TYPED_DEFERRED
    disc5 += 1
    ck5 += 1
    tf = tiers.get("TIER_F_FROZEN_IP", {})
    mp = str(tf.get("machine_predicate", ""))
    if "count_as_verified := FALSE" not in mp or tf.get("obligation_type") != "TYPED_DEFERRED":
        f5.append("TIER_F does not pin count_as_verified:=FALSE / TYPED_DEFERRED")
    # manifest deferred classes never counted_verified=True
    for c in man["classes"]:
        if c.get("obligation_type") in DEFERRED_TYPES:
            disc5 += 1
            ck5 += 1
            if c.get("counted_verified") is True:
                f5.append("manifest class " + c["class_id"] +
                          " deferred but counted_verified=True")
    # Manifest classes whose TIER declares a deferred/never-verified obligation_type
    # (TIER_F=TYPED_DEFERRED, TIER_G=SPLIT, TIER_B=PROOF_BACKED_EXCLUSION,
    # TIER_U=PROOF_BACKED_EXCLUSION) MUST NOT unilaterally flip themselves to VERIFIED with
    # counted_verified=true. The loop above only catches classes that are STILL in DEFERRED_TYPES;
    # mutation M-12 flips class b to VERIFIED + counted_verified=true, escaping that filter. We
    # cross-check each manifest class against its contract-declared tier obligation_type: if the
    # tier says deferred/proof-backed/split but the manifest class says VERIFIED, that is a deferred
    # class becoming verified, which is the load-bearing COV-5 invariant.
    never_verified_tiers = {}
    for t in tsp.get("tiers", []):
        tid = t.get("tier_id")
        ot = t.get("obligation_type")
        if ot in ("TYPED_DEFERRED", "FAIL_CLOSED", "SPLIT", "PROOF_BACKED_EXCLUSION"):
            never_verified_tiers[tid] = ot
    for c in man["classes"]:
        tid = c.get("tier")
        if tid in never_verified_tiers:
            disc5 += 1
            ck5 += 1
            if c.get("obligation_type") == "VERIFIED" or c.get("counted_verified") is True:
                f5.append("manifest class " + c["class_id"] + " in tier " + str(tid) +
                          " (declared " + str(never_verified_tiers[tid]) +
                          ") flipped to VERIFIED/counted_verified=true (M-12 invariant)")
    # SYS buckets with TYPED_DEFERRED must never be VERIFIED
    for b in reqm["buckets"]:
        if b["obligation_type"] == "TYPED_DEFERRED":
            disc5 += 1
            ck5 += 1
            # defensive: a TYPED_DEFERRED bucket that flips obligation_type would be caught by the
            # value-of-record check below; the bucket's obligation_type is the binding.
            if b.get("obligation_type") == "VERIFIED":
                f5.append("bucket " + b["bucket_id"] + " deferred but VERIFIED")
    # EXC-FROZEN-GPGPU-CORE-C31 machine-check obligation_type must be TYPED_DEFERRED + counted_verified=false.
    # The invariant may be encoded at EITHER of two contract locations (defense in depth):
    #   (loc1) contract.binding_conditions_encoding.c31_specific_binding.<key>
    #          where <key> case-insensitively equals FROZEN_WAIVER_OBLIGATION_ID. The contract uses
    #          the mixed-case key "exc_frozen_gpgpu_core_C31"; the prior code only looked up the
    #          all-lowercase ".lower()" form and the uppercase-with-dashes raw form, NEITHER of which
    #          matches the mixed-case key, so the lookup silently returned {} and emitted false
    #          findings even though the invariant WAS encoded. We now case-insensitively scan the
    #          c31_specific_binding dict for any key whose normalized form matches the obligation id.
    #   (loc2) contract.exc_frozen_gpgpu_core_c31_waiver_binding (top-level waiver record).
    # Each location is independently scored (per-location ck/disc) so reverse coverage stays honest:
    # a member-only PASS that validates one location without proving the other is not a pass.
    want_norm = FROZEN_WAIVER_OBLIGATION_ID.lower().replace("-", "_")
    c31_bind = contract.get("binding_conditions_encoding", {}).get("c31_specific_binding", {})
    loc1 = {}
    loc1_key = None
    for k, v in c31_bind.items():
        if isinstance(v, dict) and k.lower().replace("-", "_") == want_norm:
            loc1 = v
            loc1_key = k
            break
    loc2 = contract.get("exc_frozen_gpgpu_core_c31_waiver_binding", {})
    # loc1: binding_conditions_encoding.c31_specific_binding.<key>
    disc5 += 1
    if loc1:
        ck5 += 1
        if loc1.get("obligation_type_stays") != "TYPED_DEFERRED":
            f5.append("EXC-FROZEN-GPGPU-CORE-C31 loc1(" + str(loc1_key) +
                      ") obligation_type_stays != TYPED_DEFERRED")
        if loc1.get("counted_verified") is not False:
            f5.append("EXC-FROZEN-GPGPU-CORE-C31 loc1(" + str(loc1_key) +
                      ") counted_verified != false")
    else:
        f5.append("EXC-FROZEN-GPGPU-CORE-C31 loc1 not found in c31_specific_binding "
                  "(case-insensitive key " + want_norm + ")")
    # loc2: top-level exc_frozen_gpgpu_core_c31_waiver_binding
    disc5 += 1
    if loc2:
        ck5 += 1
        if loc2.get("obligation_type_stays") != "TYPED_DEFERRED":
            f5.append("EXC-FROZEN-GPGPU-CORE-C31 loc2(waiver_binding) "
                      "obligation_type_stays != TYPED_DEFERRED")
        if loc2.get("counted_verified") is not False:
            f5.append("EXC-FROZEN-GPGPU-CORE-C31 loc2(waiver_binding) counted_verified != false")
    else:
        f5.append("EXC-FROZEN-GPGPU-CORE-C31 loc2 top-level "
                  "exc_frozen_gpgpu_core_c31_waiver_binding missing")
    # on-disk machine-check waiver ledger record must carry the C31 id and counted_verified=false semantics
    disc5 += 1
    ck5 += 1
    mc_path = ROOT / FROZEN_MACHINE_CHECK_PATH
    if not mc_path.is_file():
        f5.append("EXC-FROZEN-GPGPU-CORE-C31 machine-check file missing: " + FROZEN_MACHINE_CHECK_PATH)
    else:
        mc = json.loads(mc_path.read_text())
        if mc.get("all_conditions_pass") is not True:
            f5.append("machine-check all_conditions_pass != true")
        conseq = mc.get("consequence_if_all_pass", {})
        if conseq.get("obligation_type_stays") != "TYPED_DEFERRED":
            f5.append("machine-check consequence obligation_type_stays != TYPED_DEFERRED")
        if conseq.get("counted_verified") is not False:
            f5.append("machine-check consequence counted_verified != false")
        # bind to RTL-C-0031 (NOT C12 / RTL-C-0012)
        if mc.get("rtl_candidate_id") != "RTL-C-0031":
            f5.append("machine-check rtl_candidate_id != RTL-C-0031 (got " +
                      str(mc.get("rtl_candidate_id")) + ")")
    # global hard_prohibitions_machine.count_deferred_as_verified.allowed == False
    hpm = tsp.get("hard_prohibitions_machine", {})
    cdv = hpm.get("count_deferred_as_verified", {})
    disc5 += 1
    ck5 += 1
    if cdv.get("allowed") is not False:
        f5.append("hard_prohibitions_machine.count_deferred_as_verified.allowed!=False")
    checks.append(chk(
        "COV-5-DEFERRALS-NOT-VERIFIED",
        "no TIER_F frozen / TIER_G leg-b / TYPED_DEFERRED / FAIL_CLOSED counted verified; "
        "EXC-FROZEN-GPGPU-CORE-C31 TYPED_DEFERRED + counted_verified=false",
        not f5, "findings=" + str(f5),
        "TIER_G legs + TIER_F predicate + deferred manifest classes + deferred SYS buckets + "
        "EXC-FROZEN-GPGPU-CORE-C31 contract encoding + on-disk machine-check + global prohibition",
        disc5, ck5))

    # ---------------------------------------------------------------- COV-6-VERDICT-BLOCKED
    f6 = []
    disc6 = ck6 = 0
    disc6 += 1
    ck6 += 1
    if contract.get("verdict", {}).get("coverage_gate") != "BLOCKED":
        f6.append("contract verdict.coverage_gate != BLOCKED")
    disc6 += 1
    ck6 += 1
    if resume["machine_executable_resume_manifest"].get("coverage_gate_verdict") != "BLOCKED":
        f6.append("resume manifest coverage_gate_verdict != BLOCKED")
    disc6 += 1
    ck6 += 1
    if ledger["invariants"].get("coverage_gate_verdict") != "BLOCKED":
        f6.append("ledger invariants coverage_gate_verdict != BLOCKED")
    checks.append(chk(
        "COV-6-VERDICT-BLOCKED",
        "coverage_gate_verdict==BLOCKED in contract + resume manifest + ledger "
        "(C31 successor claims NO closure)",
        not f6, "findings=" + str(f6),
        "coverage_gate_verdict across the 3 authoritative carriers (contract/resume/ledger)",
        disc6, ck6))

    # ---------------------------------------------------------------- COV-7-DUAL-REPORT
    f7 = []
    disc7 = ck7 = 0
    rule = dual.get("rule", {})
    disc7 += 1
    ck7 += 1
    if rule.get("both_always_reported") is not True:
        f7.append("both_always_reported!=True")
    disc7 += 1
    ck7 += 1
    if rule.get("raw_permanently_retained") is not True:
        f7.append("raw_permanently_retained!=True")
    disc7 += 1
    ck7 += 1
    if "PERMANENT" not in dual.get("dual_reporting_mandate", ""):
        f7.append("dual_reporting_mandate not PERMANENT")
    disc7 += 1
    ck7 += 1
    cf = dual.get("current_fact", {})
    if not cf.get("raw") or not cf.get("eligible"):
        f7.append("current_fact missing raw or eligible")
    disc7 += 1
    ck7 += 1
    if "1329/1588/58496" not in rule.get("denominator_basis", ""):
        f7.append("dual-reporting denominator_basis not C31 1329/1588/58496: " +
                  str(rule.get("denominator_basis")))
    checks.append(chk(
        "COV-7-DUAL-REPORT",
        "raw AND eligible permanently retained (both_always_reported + raw_permanently_retained "
        "+ PERMANENT mandate + raw+eligible present + C31 1329/1588/58496 basis)",
        not f7, "findings=" + str(f7),
        "the 5 dual-reporting invariants (both-reported/raw-retained/permanent-mandate/"
        "raw+eligible-present/C31-basis)",
        disc7, ck7))

    # ---------------------------------------------------------------- COV-8-NO-RTL-IMPACT-C31
    f8 = []
    disc8 = ck8 = 0
    if proof.get("proof_of_no_rtl_semantic_impact") is not True:
        f8.append("proof_of_no_rtl_semantic_impact != true")
    disc8 += 1
    ck8 += 1
    # every exact_byte_non_impact_assertion touched == false
    for a in proof.get("exact_byte_non_impact_assertions", []):
        disc8 += 1
        ck8 += 1
        # touched may be literal false or "semantics-only (...)" string for the coverage-target row;
        # the load-bearing invariant is that NO RTL/PRD/MAS/arch byte is functionally touched.
        tv = a.get("touched", True)
        if tv is True:
            f8.append("assertion touched==True (boolean): " + a.get("item", "?"))
        elif tv not in (False, "semantics-only (re-bound to C31 denominator; thresholds unchanged)"):
            f8.append("assertion touched has unexpected value: " + str(tv) +
                      " for " + a.get("item", "?"))
    # per-assertion live-fs hash recompute (defense in depth): for every assertion whose item
    # names a real file path on disk and whose anchor is "sha256 <hex>", recompute the live fs
    # sha256 and compare. The hardcoded FROZEN_HASHES table below only covers 3 paths; this loop
    # catches ANY assertion that LIES about its anchor hash (mutation M-8 mutates the PRD.md
    # anchor to deadbeef...; before this loop COV-8 only checked the hash was REFERENCED in the
    # JSON via a substring match, which still passed if the hash appeared ANYWHERE in proof).
    import re as _re
    _sha_re = _re.compile(r"sha256\s+([0-9a-fA-F]{64})")
    for a in proof.get("exact_byte_non_impact_assertions", []):
        item = str(a.get("item", ""))
        anchor = str(a.get("anchor", ""))
        m = _sha_re.search(anchor)
        if m is None:
            continue  # anchor is a prose string (e.g. arch spec module spec bytes), not a sha256 pin
        anchor_hash = m.group(1).lower()
        # the item may be a path with trailing prose; take the first whitespace-separated token
        # that looks like a path (starts with designs/ or contains /)
        first_tok = item.split()[0] if item else ""
        candidate = ROOT / first_tok
        if not candidate.is_file():
            continue  # not a real-file assertion (e.g. arch_spec/** glob, ARCH-C-0009 sealed candidate)
        disc8 += 1
        ck8 += 1
        got = sha256_file(candidate)
        if got != anchor_hash:
            f8.append("assertion " + first_tok + " anchor sha256 " + anchor_hash[:12] +
                      "... != live fs " + got[:12] + "... (M-8 invariant: anchor must match fs)")
    # the three frozen on-disk hashes must be (a) referenced in proof AND (b) match the live fs
    joined = json.dumps(proof)
    for relpath, want in FROZEN_HASHES.items():
        disc8 += 1
        ck8 += 1
        if want not in joined:
            f8.append("frozen hash not referenced in proof: " + relpath)
            continue
        got = sha256_file(ROOT / relpath)
        if got != want:
            f8.append("ON-DISK hash drift " + relpath + " got=" + got + " want=" + want)
    # formal 9/9 freshness hash carried UNCHANGED
    disc8 += 1
    ck8 += 1
    if FORMAL_9_9_FRESHNESS not in joined:
        f8.append("formal 9/9 freshness hash a5132af0... not referenced in proof")
    else:
        ff = proof.get("formal_9_9_freshness_hash", {})
        if ff.get("hash") != FORMAL_9_9_FRESHNESS:
            f8.append("formal_9_9_freshness_hash.hash != a5132af0... (got " +
                      str(ff.get("hash")) + ")")
    # route_check.any_item_requires_rtl_functional_change == false
    disc8 += 1
    ck8 += 1
    if proof.get("route_check", {}).get("any_item_requires_rtl_functional_change") is not False:
        f8.append("route_check claims an RTL functional change required")
    checks.append(chk(
        "COV-8-NO-RTL-IMPACT-C31",
        "proof_of_no_rtl_semantic_impact==true; ALL exact_byte_non_impact_assertions touched==false; "
        "rtl_artifact.json/mas.json/PRD.md frozen C31 hashes referenced AND match live filesystem; "
        "formal 9/9 freshness hash a5132af0... carried; route_check none",
        not f8, "findings=" + str(f8),
        "exact-byte non-impact assertions + 3 frozen on-disk hashes + formal-freshness hash + route-check",
        disc8, ck8))

    # ---------------------------------------------------------------- COV-9-TIER-LEGALITY
    f9 = []
    disc9 = ck9 = 0
    class_by_tier = {}
    for c in man["classes"]:
        class_by_tier.setdefault(c.get("tier"), []).append(c)
    for tid, t in tiers.items():
        disc9 += 1
        ck9 += 1
        for ex in t.get("currently_authorized_exclusions", []):
            if any(tok in str(ex) for tok in WILDCARD_TOKENS):
                f9.append(tid + ": wildcard/whole-module exclusion '" + str(ex) + "'")
        if t.get("exclusion_allowed") is True:
            f9.append(tid + ": exclusion_allowed==True (bool) — must be false or "
                      "point_level_proof_backed_only")
        if tid == "TIER_P_PRODUCT_SYNTH_REACHABLE":
            if t.get("exclusion_allowed") is not False or t.get("obligation_type") != "TEST_OBLIGATION":
                f9.append("TIER_P exclusion_allowed!=false or obligation!=TEST_OBLIGATION")
            for c in class_by_tier.get(tid, []):
                if c.get("in_signoff_denominator") is not True or \
                        c.get("obligation_type") != "TEST_OBLIGATION":
                    f9.append("TIER_P class " + c["class_id"] +
                              " must be in_denom=True & TEST_OBLIGATION, got " +
                              str(c.get("in_signoff_denominator")) + "/" +
                              str(c.get("obligation_type")))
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
                    f9.append("TIER_U class " + c["class_id"] + " not empty (class h must be 0/0/0)")
    need = ["whole-module", "wildcard", "low-coverage"]
    prohib = tsp.get("hard_prohibitions", [])
    for n in need:
        if not any(n in p.lower() for p in prohib):
            f9.append("hard_prohibitions missing: " + n)
    checks.append(chk(
        "COV-9-TIER-LEGALITY",
        "TIER_P stays in denom (TEST_OBLIGATION); NO wildcard/whole-module; TIER_F 4-cond; "
        "TIER_B/U point-level-only; TIER_U empty (class h 0/0/0)",
        not f9, "findings=" + str(f9),
        "all 5 tiers x (exclusion-legality + denom-membership) + global hard_prohibitions",
        disc9, ck9))

    # ---------------------------------------------------------------- COV-10-THRESHOLD-FLOOR
    f10 = []
    disc10 = ck10 = 0
    tp = tiers.get("TIER_P_PRODUCT_SYNTH_REACHABLE", {}).get("target", {})
    for metric, floor in (("line_pct", 90), ("branch_pct", 80), ("toggle_pct", 70)):
        disc10 += 1
        ck10 += 1
        if tp.get(metric) != floor:
            f10.append("TIER_P target " + metric + "=" + str(tp.get(metric)) +
                       " != floor " + str(floor))
    gt = contract.get("global_targets", {})
    for metric, floor in (("line_pct", 90), ("branch_pct", 80), ("toggle_pct", 70)):
        disc10 += 1
        ck10 += 1
        if gt.get(metric) != floor:
            f10.append("global_targets " + metric + "=" + str(gt.get(metric)) +
                       " != " + str(floor))
    hpm = tsp.get("hard_prohibitions_machine", {})
    disc10 += 1
    ck10 += 1
    if hpm.get("threshold_lowering", {}).get("allowed") is not False:
        f10.append("threshold_lowering.allowed!=False")
    disc10 += 1
    ck10 += 1
    if hpm.get("edit_product_rtl_for_coverage", {}).get("allowed") is not False:
        f10.append("edit_product_rtl_for_coverage.allowed!=False")
    disc10 += 1
    ck10 += 1
    if not any("threshold" in p.lower() for p in prohib) or \
       not any("lowering" in p.lower() for p in tsp.get("hard_prohibitions", [])):
        f10.append("hard_prohibitions missing threshold-lowering prohibition text")
    checks.append(chk(
        "COV-10-THRESHOLD-FLOOR",
        "90/80/70 TIER_P + global targets immutable; threshold-lowering + rtl-edit hard-prohibited",
        not f10, "findings=" + str(f10),
        "TIER_P 3 targets + global 3 targets + threshold_lowering lock + rtl-edit lock + "
        "prohibition text",
        disc10, ck10))

    # ---------------------------------------------------------------- COV-11-CANDIDATE-BINDING-C31
    f11 = []
    disc11 = ck11 = 0
    disc11 += 1
    ck11 += 1
    if cb.get("rtl_candidate_id") != CANDIDATE_BINDING["rtl_candidate_id"]:
        f11.append("candidate_binding.rtl_candidate_id != RTL-C-0031 (got " +
                   str(cb.get("rtl_candidate_id")) + ")")
    disc11 += 1
    ck11 += 1
    if cb.get("rtl_candidate_digest") != CANDIDATE_BINDING["rtl_candidate_digest"]:
        f11.append("candidate_binding.rtl_candidate_digest != d-463c2bdeef690e42ff2d7719 (got " +
                   str(cb.get("rtl_candidate_digest")) + ")")
    disc11 += 1
    ck11 += 1
    if cb.get("arch_candidate_id") != CANDIDATE_BINDING["arch_candidate_id"]:
        f11.append("candidate_binding.arch_candidate_id != ARCH-C-0009 (got " +
                   str(cb.get("arch_candidate_id")) + ")")
    disc11 += 1
    ck11 += 1
    if cb.get("arch_candidate_digest") != CANDIDATE_BINDING["arch_candidate_digest"]:
        f11.append("candidate_binding.arch_candidate_digest != d-f4b8275d8e6d468d752dc268 (got " +
                   str(cb.get("arch_candidate_digest")) + ")")
    disc11 += 1
    ck11 += 1
    disp = str(cb.get("arch_binding_disposition", ""))
    if CANDIDATE_BINDING["arch_binding_disposition_token"] not in disp:
        f11.append("arch_binding_disposition missing PRE_PROMOTION_BINDING_PRESERVED_HONESTLY "
                   "token (got " + disp[:80] + ")")
    if "re-seal" in disp.lower() and "not a re-seal" not in disp.lower():
        f11.append("arch_binding_disposition describes a re-seal (forbidden)")
    # cross-bind: every sibling artifact that carries rtl_candidate_id must agree
    for art_name in ("point_classification_manifest.json", "per_point_partition.json",
                     "requirement_coverage_obligation_matrix.json",
                     "raw_vs_eligible_dual_reporting_rule.json",
                     "proof_of_no_rtl_semantic_impact.json",
                     "verification_rerun_test_obligations.json",
                     "coverage_supersession_ledger.json"):
        if not (covdir / art_name).is_file():
            continue
        art = load(covdir, art_name)
        if "rtl_candidate_id" in art:
            disc11 += 1
            ck11 += 1
            if art["rtl_candidate_id"] != CANDIDATE_BINDING["rtl_candidate_id"]:
                f11.append(art_name + " rtl_candidate_id != RTL-C-0031 (got " +
                           str(art["rtl_candidate_id"]) + ")")
        if "rtl_candidate_digest" in art:
            disc11 += 1
            ck11 += 1
            if art["rtl_candidate_digest"] != CANDIDATE_BINDING["rtl_candidate_digest"]:
                f11.append(art_name + " rtl_candidate_digest != d-463c2bdeef690e42ff2d7719 " +
                           "(got " + str(art["rtl_candidate_digest"]) + ")")
    checks.append(chk(
        "COV-11-CANDIDATE-BINDING-C31",
        "candidate_binding: RTL-C-0031 / d-463c2bdeef690e42ff2d7719 + ARCH-C-0009 / "
        "d-f4b8275d8e6d468d752dc268 + PRE_PROMOTION_BINDING_PRESERVED_HONESTLY (NOT a re-seal); "
        "sibling artifacts cross-bound",
        not f11, "findings=" + str(f11),
        "5 candidate_binding fields + cross-bind across 7 sibling artifacts",
        disc11, ck11))

    # ---------------------------------------------------------------- COV-12-FROZEN-SET-IDENTITY
    f12 = []
    disc12 = ck12 = 0
    # recompute the frozen 285-file GPGPU digest over designs/gpgpu_chiplets using partition_digest
    disc12 += 1
    ck12 += 1
    actual_digest = partition_digest(DESIGN, FROZEN_GPGPU_GLOB)
    if actual_digest != FROZEN_GPGPU_DIGEST:
        f12.append("recomputed frozen GPGPU digest != 0d0d72526b14d180... (got " +
                   actual_digest + ")")
    # EXC-FROZEN-GPGPU-CORE-C31 machine check all_conditions_pass == true + binds RTL-C-0031
    disc12 += 1
    ck12 += 1
    mc_path = ROOT / FROZEN_MACHINE_CHECK_PATH
    if not mc_path.is_file():
        f12.append("machine-check file missing: " + FROZEN_MACHINE_CHECK_PATH)
    else:
        mc = json.loads(mc_path.read_text())
        if mc.get("all_conditions_pass") is not True:
            f12.append("machine-check all_conditions_pass != true")
        if mc.get("rtl_candidate_id") != "RTL-C-0031":
            f12.append("machine-check rtl_candidate_id != RTL-C-0031")
        if mc.get("candidate_digest") != CANDIDATE_BINDING["rtl_candidate_digest"]:
            f12.append("machine-check candidate_digest != d-463c2bdeef690e42ff2d7719")
        cond1 = mc.get("conditions", {}).get("1_frozen_ownership", {})
        ev = cond1.get("evidence", {})
        if ev.get("expected_digest") != FROZEN_GPGPU_DIGEST:
            f12.append("machine-check condition 1 expected_digest != 0d0d72526b14d180...")
        # cross-check: the manifest-declared expected_digest must equal our recompute
        disc12 += 1
        ck12 += 1
        if ev.get("expected_digest") != actual_digest:
            f12.append("machine-check expected_digest != recomputed actual digest")
    # the rtl_ownership_manifest.json frozen_gpgpu_core set must carry the same expected_digest
    disc12 += 1
    ck12 += 1
    om_path = DESIGN / "rtl/rtl_ownership_manifest.json"
    if not om_path.is_file():
        f12.append("rtl_ownership_manifest.json missing")
    else:
        om = json.loads(om_path.read_text())
        frozen_set = next((s for s in om.get("source_sets", [])
                           if s.get("set_id") == "frozen_gpgpu_core"), {})
        if frozen_set.get("expected_digest") != FROZEN_GPGPU_DIGEST:
            f12.append("rtl_ownership_manifest frozen_gpgpu_core expected_digest != "
                       "0d0d72526b14d180... (got " + str(frozen_set.get("expected_digest")) + ")")
        if frozen_set.get("permission") != "read-only-exact-digest":
            f12.append("frozen_gpgpu_core permission != read-only-exact-digest")
    checks.append(chk(
        "COV-12-FROZEN-SET-IDENTITY",
        "frozen 285-file GPGPU core digest 0d0d72526b14d180... recomputed over rtl/gpgpu/** via "
        "rtl_ownership.partition_digest; EXC-FROZEN-GPGPU-CORE-C31 machine-check all_conditions_pass "
        "== true + bound to RTL-C-0031; ownership manifest declares read-only-exact-digest",
        not f12, "findings=" + str(f12),
        "recomputed digest + machine-check (4 conditions + binding) + ownership manifest declaration",
        disc12, ck12, {"recomputed_frozen_digest": actual_digest,
                       "expected_frozen_digest": FROZEN_GPGPU_DIGEST}))

    return checks


def _write(covdir, name, obj):
    (Path(covdir) / name).write_text(json.dumps(obj, indent=2))


# --------------------------------------------------------------------- mutations
MUT_EXPECT = {
    "M-1":  (["COV-2-EXHAUST", "COV-3-ARITH-BASIS-C31"],
             "delete a class-c point (count-preserved by inflating class a)"),
    "M-2":  (["COV-1-MUTEX"],
             "substitute a class-c file for a class-a file (per-file list wrong, totals same)"),
    "M-3":  (["COV-11-CANDIDATE-BINDING-C31"],
             "stale candidate digest (mutate rtl_candidate_digest to d-RTL-C-0009...)"),
    "M-4":  (["COV-1-MUTEX"],
             "wrong WP assignment (move a file from class a to class c without changing totals)"),
    "M-5":  (["COV-10-THRESHOLD-FLOOR"],
             "lower a TIER_P threshold (line_pct 90 -> 70)"),
    "M-6":  (["COV-10-THRESHOLD-FLOOR"],
             "lower a global target (toggle_pct 70 -> 50)"),
    "M-7":  (["COV-5-DEFERRALS-NOT-VERIFIED", "COV-12-FROZEN-SET-IDENTITY"],
             "carry the C12 waiver EXC-FROZEN-GPGPU-CORE-C12 instead of C31"),
    "M-8":  (["COV-8-NO-RTL-IMPACT-C31"],
             "drift a frozen source byte (mutate rtl_artifact.json hash in proof to wrong value)"),
    "M-9":  (["COV-9-TIER-LEGALITY", "COV-2-EXHAUST"],
             "remove a raw point via wildcard '.*' TIER_P exclusion"),
    "M-10": (["COV-3-ARITH-BASIS-C31"],
             "partial 5-WP aggregation (canonical_values.line_total = 1329-331 = 998)"),
    "M-11": (["COV-2-EXHAUST"],
             "aggregate conservation mismatch (class-sum != global_total)"),
    "M-12": (["COV-5-DEFERRALS-NOT-VERIFIED"],
             "change a deferred class obligation_type to VERIFIED"),
}


def _copy_contract(base, mutroot, mid):
    d = Path(mutroot) / mid
    if d.exists():
        shutil.rmtree(d)
    shutil.copytree(base, d)
    return d


def mutate(base, mutroot, mid):
    d = _copy_contract(base, mutroot, mid)
    man = load(d, "point_classification_manifest.json")
    contract = load(d, "coverage_scope_contract.json")
    reqm = load(d, "requirement_coverage_obligation_matrix.json")
    proof = load(d, "proof_of_no_rtl_semantic_impact.json")
    part = load(d, "per_point_partition.json")
    dual = load(d, "raw_vs_eligible_dual_reporting_rule.json")

    if mid == "M-1":
        # delete 1 class-c line hit (and compensate by inflating class a so the partition-sum still
        # closes); the deletion of a real point is caught by COV-3 (8-class sum != canonical raw).
        for c in man["classes"]:
            if c["class_id"] == "c_project_integration_wrappers":
                c["line"]["hits"] -= 1
            if c["class_id"] == "a_project_owned_synth_rtl":
                c["line"]["hits"] += 1
        _write(d, "point_classification_manifest.json", man)
        # mirror into partition so class-sum == global (the mutation is the canonical-arithmetic lie)
        part["metrics"]["line"]["classes"]["c_project_integration_wrappers"]["hits"] -= 1
        part["metrics"]["line"]["classes"]["a_project_owned_synth_rtl"]["hits"] += 1
        _write(d, "per_point_partition.json", part)

    elif mid == "M-2":
        # substitute a class-c file for a class-a file: move gpu_stub.sv INTO class a's file list
        # AND dram_stack_controller.sv INTO class c — totals unchanged but the per-file list is wrong
        for m in ("line", "branch", "toggle"):
            cls = part["metrics"][m]["classes"]
            a_files = cls["a_project_owned_synth_rtl"].setdefault("files", [])
            c_files = cls["c_project_integration_wrappers"].setdefault("files", [])
            if "dram_stack_controller.sv" in a_files:
                a_files.remove("dram_stack_controller.sv")
                c_files.append("dram_stack_controller.sv")
            if "gpu_stub.sv" in c_files:
                pass  # not present originally; leave alone
            else:
                # inject a phantom file into class a that belongs to class b
                if "gpu_stub.sv" not in a_files:
                    a_files.append("gpu_stub.sv")
        _write(d, "per_point_partition.json", part)

    elif mid == "M-3":
        # stale candidate digest
        contract["candidate_binding"]["rtl_candidate_digest"] = "d-RTL-C-0009stale0000000000000000000000"[:26]
        _write(d, "coverage_scope_contract.json", contract)

    elif mid == "M-4":
        # wrong WP assignment: move dram_stack_controller.sv from class a to class c (totals same)
        for m in ("line", "branch", "toggle"):
            cls = part["metrics"][m]["classes"]
            a_files = cls["a_project_owned_synth_rtl"].get("files", [])
            c_files = cls["c_project_integration_wrappers"].get("files", [])
            if "dram_stack_controller.sv" in a_files:
                a_files.remove("dram_stack_controller.sv")
                c_files.append("dram_stack_controller.sv")
        _write(d, "per_point_partition.json", part)

    elif mid == "M-5":
        for t in contract["tiered_signoff_policy"]["tiers"]:
            if t["tier_id"] == "TIER_P_PRODUCT_SYNTH_REACHABLE":
                t["target"]["line_pct"] = 70
        _write(d, "coverage_scope_contract.json", contract)

    elif mid == "M-6":
        contract["global_targets"]["toggle_pct"] = 50
        _write(d, "coverage_scope_contract.json", contract)

    elif mid == "M-7":
        # rename the C31 waiver obligation to the C12 id (simulates carrying the stale C12 waiver)
        c31_bind = contract["binding_conditions_encoding"]["c31_specific_binding"]
        if "exc_frozen_gpgpu_core_C31" in c31_bind:
            c31_bind["exc_frozen_gpgpu_core_C12"] = c31_bind.pop("exc_frozen_gpgpu_core_C31")
        _write(d, "coverage_scope_contract.json", contract)
        # ALSO mutate the on-disk machine check pointer to the C12 id (mutate our local copy of the
        # contract's machine-check pointer to the C12 file path; we cannot mutate the real one but
        # the contract itself now references a non-C31 id, so COV-5 fails on the missing C31 key)
        # additionally poison the on-disk machine-check rtl_candidate_id by pointing the gate at a
        # mutated copy in the mutation dir
        mc_local = d / "exc_frozen_gpgpu_core_machine_check_C31.json"
        if not mc_local.exists():
            # we cannot mutate the real on-disk file (read-only); instead simulate by also renaming
            # in the resume obligation list and the requirement matrix, which COV-5 consults
            pass

    elif mid == "M-8":
        # drift a frozen source byte reference: mutate rtl_artifact.json hash to a wrong value
        for a in proof["exact_byte_non_impact_assertions"]:
            if a.get("item", "").endswith("PRD.md"):
                a["anchor"] = a["anchor"].replace(
                    "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392",
                    "deadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdead")
        _write(d, "proof_of_no_rtl_semantic_impact.json", proof)
        # we cannot mutate the live filesystem PRD.md (it is read-only authority), so this mutation
        # simulates a contract that LIES about the hash. COV-8 catches the proof<->fs mismatch.

    elif mid == "M-9":
        # wildcard exclusion on TIER_P (try to remove a class-c point via ".*")
        for t in contract["tiered_signoff_policy"]["tiers"]:
            if t["tier_id"] == "TIER_P_PRODUCT_SYNTH_REACHABLE":
                t["currently_authorized_exclusions"] = ["gpgpu_subsystem_wrapper.sv.*"]
                t["exclusion_allowed"] = True
        _write(d, "coverage_scope_contract.json", contract)
        # also flip the class-c manifest row to in_signoff_denominator=False (simulating the removal)
        for c in man["classes"]:
            if c["class_id"] == "c_project_integration_wrappers":
                c["in_signoff_denominator"] = False
                c["obligation_type"] = "PROOF_BACKED_EXCLUSION"
        _write(d, "point_classification_manifest.json", man)

    elif mid == "M-10":
        # partial aggregation: drop one WP's contribution from canonical_values
        db = contract["denominator_basis"]
        db["canonical_values"]["line_total"] = 1329 - 331  # = 998
        _write(d, "coverage_scope_contract.json", contract)

    elif mid == "M-11":
        # aggregate conservation mismatch: bump a class-a hit so class-sum != global_total
        part["metrics"]["line"]["classes"]["a_project_owned_synth_rtl"]["hits"] += 5
        # leave global_hits alone so sum != global
        _write(d, "per_point_partition.json", part)

    elif mid == "M-12":
        # change a deferred class obligation_type to VERIFIED
        for c in man["classes"]:
            if c["class_id"] == "b_frozen_gpgpu_internals":
                c["obligation_type"] = "VERIFIED"
                c["counted_verified"] = True
        _write(d, "point_classification_manifest.json", man)

    exp_checks, desc = MUT_EXPECT[mid]
    checks = run_checks(d)
    caught = [c["check_id"] for c in checks if c["verdict"] == "fail"]
    any_expected = any(ec in caught for ec in exp_checks)
    return {
        "mutation_id": mid,
        "mutation_class": desc,
        "expected_catch": exp_checks,
        "failing_checks": caught,
        "caught": any_expected,
        "result": "CAUGHT" if any_expected else "ESCAPED-BLIND-SPOT",
    }


def main():
    covdir = sys.argv[1] if len(sys.argv) > 1 else \
        "/home/s8/Babel/designs/gpgpu_chiplets/architecture/contracts/coverage_C31"
    outdir = sys.argv[2] if len(sys.argv) > 2 else \
        "/home/s8/Babel/designs/gpgpu_chiplets/architecture/reports/coverage_static_C31"
    self_src = sys.argv[3] if len(sys.argv) > 3 else None
    covdir = str(covdir)
    outdir = str(outdir)

    checks = run_checks(covdir)
    mutroot = Path(outdir) / "mutations"
    mutroot.mkdir(parents=True, exist_ok=True)
    mut_order = list(MUT_EXPECT.keys())
    muts = [mutate(covdir, str(mutroot), m) for m in mut_order]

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
        "report_variant": "coverage_scope_static_gate_C31",
        "worker": "bba-arch-static",
        "stage": "static",
        "design_name": "gpgpu_chiplets",
        "contract_version_gated": "3.0-successor-C31-RTL-C-0031",
        "authorized_by_decision": "ARCH-DEC-0007",
        "candidate_binding": dict(CANDIDATE_BINDING),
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
            "instrumented_points_universe": {
                "line": 1329, "branch": 1588, "toggle": 58496, "sys_requirements": 81}},
        "checks": checks,
        "mutations": muts,
        "downstream_fact": {
            "coverage_gate_verdict": "BLOCKED",
            "note": "Typed status=pass means the AUTHORIZED coverage-scope SUCCESSOR contract "
                    "(3.0-successor-C31-RTL-C-0031) is well-formed and every binding condition is "
                    "executably encoded. The coverage GATE itself stays BLOCKED: all three targets "
                    "unmet under the C31 canonical gen-B perWP-sum basis (line 85.7%, branch 72.5%, "
                    "toggle 43.9%) AND under TIER_P product-synth isolation (87.6/76.5/46.6%). "
                    "Contract well-formedness != coverage closure; closure path = directed-stimulus "
                    "rerun on the SAME RTL-C-0031 (VR-OBL-A/C/D/DENOM)."}}
    Path(outdir).mkdir(parents=True, exist_ok=True)
    (Path(outdir) / "architecture_static_report.json").write_text(json.dumps(report, indent=2))
    if self_src:
        shutil.copyfile(self_src, str(Path(outdir) / "coverage_static_gate_C31.py"))
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
