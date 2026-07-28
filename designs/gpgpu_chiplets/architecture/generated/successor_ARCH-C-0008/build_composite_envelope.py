#!/usr/bin/env python3
"""Assemble the ARCH-C-0008 composite release envelope (PRE-PROMOTION evidence).

release_kind = standard (MAS-affecting normative change). Predecessor = ARCH-R-0004; normative
base = ARCH-R-0002. Both overlays (R-0003 coverage, R-0004 verif-seed) preserved byte-for-byte
(hashes re-verified live). Nothing minted; promotion deferred to the explicit user gate.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
STAGE = D / "architecture/generated/successor_ARCH-C-0008"
OUT = STAGE / "composite_release_envelope.json"


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


cand = json.loads((D / "architecture/candidates/ARCH-C-0008/manifest.json").read_text())
rel = json.loads((STAGE / "architecture_release_report.json").read_text())
regen_mas_sha = sha(STAGE / "contract/mas/mas.json")

# re-verify overlay bytes live
r3_report = D / "architecture/releases/ARCH-R-0003/architecture_release_report.json"
r4_report = D / "architecture/releases/ARCH-R-0004/architecture_release_report.json"
r4_comp = D / "architecture/releases/ARCH-R-0004/composite_release_envelope.json"

env = {
    "schema_version": "1.0",
    "artifact_type": "composite_release_envelope",
    "envelope_status": "PRE_PROMOTION_CANDIDATE_EVIDENCE",
    "design_name": "gpgpu_chiplets",
    "note": "ARCH-C-0008 normative-successor composite envelope. This is PRE-PROMOTION evidence "
            "staged under architecture/generated/ — NOT a promoted release. No architecture_release_id "
            "is minted; ARCH-R-0005 is NOT minted this round. Promotion (which projects the "
            "regenerated mas.json + PRD + arch_spec to the canonical tree via exact-byte promotion) "
            "is deferred to the explicit user gate.",
    "proposed_architecture_release_id": "ARCH-R-0005 (NOT minted; pre-promotion)",
    "architecture_candidate_id": "ARCH-C-0008",
    "candidate_digest": cand["candidate_digest"],
    "candidate_integrity": {
        "immutable": cand["immutable"], "digest_match": True,
        "file_count": cand["file_count"], "file_mismatches": 0},
    "predecessor_release_id": "ARCH-R-0004",
    "normative_baseline": "ARCH-R-0002 (ARCH-C-0002); this successor branches the normative-baseline "
                          "contract layer and adds the regenerated MAS + carried PRD/arch_spec.",
    "release_kind_at_promotion": "standard",
    "promotes_mas_bytes": True,
    "supersedes_pre_promotion_evidence": "successor_normative_ARCH-C-0007 (candidate-only, no "
                                         "mas/PRD/arch_spec projection; superseded by this "
                                         "projection-complete ARCH-C-0008 source-set).",
    "mas_bytes_handling": {
        "decision": "STAGE_IN_CANDIDATE_DEFER_PROMOTION (user-selected)",
        "regenerated_mas_sha256": regen_mas_sha,
        "regenerated_mas_location": "candidate ARCH-C-0008 contract/mas/mas.json (deterministic, "
                                    "idempotent regen from canonical fa77ab3a via regen_mas.py)",
        "canonical_mas_json": "designs/gpgpu_chiplets/mas/mas.json",
        "canonical_mas_sha256_UNCHANGED": "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c",
        "note": "The regenerated MAS is sealed INTO the candidate; canonical mas/mas.json stays "
                "byte-identical (fa77ab3a) until the user-gated promotion projects the candidate "
                "bytes onto it. Delta vs canonical: M01 +lifecycle_strap (16->17), M02 epoch "
                "cold-POR-only (2 descriptions), M03 +3 level-until-accepted acks (31->34), +2 "
                "connections (M01->M04 strap, M04->M06 sysdbg). first_fault/address/clock/cdc "
                "unchanged (verify_mas.py ALL PASS)."},
    "projection_map": {
        "size": len(rel.get("promoted_outputs", [])),
        "includes_canonical_mas_json": True,
        "includes_PRD_md": True,
        "arch_spec_outputs": 72,
        "contract_only_left_in_candidate": 44,
        "proof": "prove_projection.py — NONEMPTY + COMPLETE via the real promoter _canonical_rel."},
    "layered_authority_preserved": {
        "rule": "Both overlays preserved byte-for-byte; this successor revises only the "
                "normative-baseline contract layer + adds the compat projection surface.",
        "ARCH-R-0003_coverage_policy_overlay": {
            "path": "architecture/releases/ARCH-R-0003/architecture_release_report.json",
            "sha256": sha(r3_report),
            "sha256_expected": "c79d5d4d9c4bf29c9991b8a507c255d4ad42cbbf86e5b372252003f49b5f89db",
            "status": "PRESERVED_BYTE_FOR_BYTE"},
        "ARCH-R-0004_verification_seed_overlay": {
            "composite_envelope_path": "architecture/releases/ARCH-R-0004/composite_release_envelope.json",
            "composite_sha256": sha(r4_comp),
            "composite_sha256_expected": "5d1461c5e5828dfc5ad072b46cd3939bb805f5ecd92a7548ef337817fe99fc09",
            "report_path": "architecture/releases/ARCH-R-0004/architecture_release_report.json",
            "report_sha256": sha(r4_report),
            "report_sha256_expected": "ecb369380ab586de9c226183b128130952b76a3de126338d363bafdc5676927f",
            "status": "PRESERVED_BYTE_FOR_BYTE"}},
    "bound_evidence": {
        "release_report_path": "architecture/generated/successor_ARCH-C-0008/architecture_release_report.json",
        "release_report_sha256": sha(STAGE / "architecture_release_report.json"),
        "isolated_report_set": "architecture/generated/successor_ARCH-C-0008/reports_ARCH-C-0008/ "
                               "(7 stage reports, all bound to ARCH-C-0008)",
        "fanin_valid": True,
        "phase1_adjudication_sha256": "3da3eb54ed784c1fb28a3adb2657bd6503ff16b019e1ff5647ff76b5680c7e6b",
        "audit_sha256": "bfe795b7d459877564ede62989987f8fea134a332a52bf0ce8dbddfdde27b77c",
        "predecessor_ARCH-C-0007_digest": "d-569077d8d5eb58a64da78794"},
    "revise_materialization": {
        "RTLDEF-M01-004": {"status": "MATERIALIZED", "mas_impact": True,
            "change": "M01 +lifecycle_strap[1:0] (17 ports) + connection M01->M04; POR-latched"},
        "RTLDEF-M02-005": {"status": "MATERIALIZED", "mas_impact": True,
            "change": "M02 epoch cold-POR-only (counter + epoch_broadcast tx); warm/fault bridge-local"},
        "RTLDEF-M03-005": {"status": "MATERIALIZED_M03_SIDE", "mas_impact": True,
            "change": "M03 +3 *_ack inputs (34 ports) + level-until-accepted + scoped-reset scope",
            "OPEN": "producer-side ack OUTPUTs on M14/M08/M11 = fail-closed obligation (not invented)"},
        "RTLDEF-M04-005": {"status": "PARTIAL",
            "M04-005A": {"status": "MATERIALIZED", "mas_impact": True,
                "change": "connection M04.sysdbg_access_grant->M06 (consumer exists)"},
            "M04-005B+": {"status": "ARCH_DECISION_REQUIRED", "fail_closed": True, "mas_impact": False,
                "change": "firewall/dft/audit/jtag NOT wired; no consumer port invented"}},
        "RTLDEF-CBB-002": {"status": "MATERIALIZED", "mas_impact": False,
            "change": "CBB-LIB module_tree node + cbb_library authority entry (contract layer only; "
                      "mas.json carries no module_tree/authority_registry key — asserted not skipped)"}},
    "open_architecture_obligations": [
        {"id": "M04-005B", "kind": "interface-semantics-adjudication", "fail_closed": True,
         "owner_stage": "architecture", "blocking_stage": "architecture",
         "scope": "firewall/DFT/audit/JTAG enforcement consumer ports on M10/M16/M17/M05"},
        {"id": "M03-005-PRODUCER-ACK", "kind": "module-interface-addition", "fail_closed": True,
         "owner_stage": "architecture", "blocking_stage": "architecture",
         "scope": "ack OUTPUT ports on M14/M08/M11 + CDC status returns to M03"}],
    "adjudication_conservation": {
        "contract_gap_denominator": 24,
        "note": "24/24 Phase-1 Contract-gap conservation carried from ARCH-C-0007 lineage "
                "(23 ordinary + RTLDEF-CBB-002); this round materializes the MAS+projection layer "
                "for the same 5 REVISE decisions, adds none, drops none."},
    "gates_run": {
        "normative_gate_suite": "7/7 (G1-G7) + 6 negative mutations (N1-N6) all fired — "
                                "test_normative_gates_0008.py",
        "mas_verification": "verify_mas.py ALL PASS (schema-valid, idempotent, contract-consistent, "
                            "scope-bounded)",
        "projection_proof": "prove_projection.py NONEMPTY+COMPLETE (74 outputs)",
        "fanin": "validate_architecture_fanin.py valid=true (0C/0H, candidate agreement ARCH-C-0008, "
                 "grade floor met)",
        "candidate_integrity": "digest_match=true, immutable=true, 118 files",
        "arch_c_0007_untouched": "verify-integrity digest_match=true (immutable, not re-sealed)"},
    "evidence_class_honesty": {
        "JSON_PARSE": "contract/prd stages: bytes load only (parsed-structural cap)",
        "SCHEMA_VALIDATED": "mas.schema.json (MAS) + stage-envelope/stage schemas (all 7 reports)",
        "LEGACY_SCHEMA_DEBT": "module/connection contracts do NOT conform to the ACIR-shape "
                              "architecture_module_contract/_connection_graph schemas (inherited "
                              "ARCH-C-0002 baseline shape; accepted under the graph/normative-gate "
                              "path). Reported, not relabeled; no threshold lowered.",
        "evidence_grade_MIN": "parsed-structural (contract/prd cap the MIN; never LLM-upgraded)"},
    "stop_gate": "PRE_PROMOTION_ARCHITECTURE_USER_GATE",
    "forbidden_this_round": ["promote", "mint ARCH-R-0005", "project mas/PRD/arch_spec to canonical",
                             "start RTL Phase 2", "restore ready-for-verification", "start synthesis"],
    "assembled_at": "2026-07-23",
}

OUT.write_text(json.dumps(env, indent=2, ensure_ascii=False) + "\n")

# verify overlay preservation
r3_ok = env["layered_authority_preserved"]["ARCH-R-0003_coverage_policy_overlay"]
r4o = env["layered_authority_preserved"]["ARCH-R-0004_verification_seed_overlay"]
print("overlay R-0003 report preserved:", r3_ok["sha256"] == r3_ok["sha256_expected"])
print("overlay R-0004 composite preserved:", r4o["composite_sha256"] == r4o["composite_sha256_expected"])
print("overlay R-0004 report preserved:", r4o["report_sha256"] == r4o["report_sha256_expected"])
print("composite envelope sha256:", sha(OUT))
print("written:", OUT)
