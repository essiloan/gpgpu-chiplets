#!/home/s8/Babel/.venv/bin/python
"""Deterministic serializer for the 4 derived contract artifacts.

Reads the two authoritative compile_plan.py outputs + staged inputs and emits:
  requirement_verification_map.json, contract_diagnostics.json,
  verification_plan.md, verif_contract_report.json
No thresholds are re-derived here; everything is a projection of the compiled plan.
"""
from __future__ import annotations

import hashlib
import json
from collections import Counter
from pathlib import Path

BASE = Path("/home/s8/Babel")
OUT = BASE / "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract"
RTL_CAND = "RTL-C-0008"
PROFILE_ID = "system-gpgpu-no-uvm"
RUN_TAG = "run-1784175968"
FLOW_ID = "VERIF-gpgpu_chiplets-1784175968"
PROFILE_REL = ".claude/references/verification/profiles/system-gpgpu-no-uvm.yaml"


def sha256f(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


plan = json.loads((OUT / "verification_plan.json").read_text())
wps = json.loads((OUT / "verification_work_packages.json").read_text())["packages"]
reqs = plan.get("requirements", [])
e2es = plan.get("e2e_scenarios", [])
cov = plan.get("coverage_goals", [])

# --- disjoint write-set check ---
seen: dict[str, str] = {}
disjoint = True
for wp in wps:
    for ws in wp.get("write_scope", []):
        if ws in seen:
            disjoint = False
        seen[ws] = wp["package_id"]

# --- requirement_verification_map.json ---
rmap_entries = []
for r in reqs:
    tps = r.get("testpoints", [])
    rmap_entries.append({
        "req_id": r["req_id"],
        "evidence_owner": r["evidence_owner"],
        "testpoint_count": len(tps),
        "mapped": bool(tps) or bool(r.get("evidence_owner")),
        "closed": False,
        "domain": r.get("domain", ""),
    })
mapped_count = sum(1 for e in rmap_entries if e["mapped"])
rmap = {
    "schema_version": "1.0",
    "run_tag": RUN_TAG,
    "total_requirements": len(reqs),
    "mapped_count": mapped_count,
    "closed_count": 0,
    "entries": rmap_entries,
}
(OUT / "requirement_verification_map.json").write_text(
    json.dumps(rmap, indent=2, ensure_ascii=False) + "\n")

# --- verification-eligible denominator (dynamic+formal+coverage owned) ---
owner_dist = dict(Counter(r["evidence_owner"] for r in reqs))
domain_dist = dict(Counter(r.get("domain", "") for r in reqs))
eligible_owners = {"dynamic", "formal", "coverage"}
verif_eligible = sum(1 for r in reqs if r["evidence_owner"] in eligible_owners)
arch_external = owner_dist.get("architecture", 0)

# --- contract_diagnostics.json ---
diag = {
    "schema_version": "1.0",
    "run_tag": RUN_TAG,
    "profile_id": PROFILE_ID,
    "req_count": len(reqs),
    "req_count_note": ("75 SYS requirements from arch_spec/SYS/requirement_traceability.yaml "
                       "(entries[]); seed enumerates SYS-001..075; run-spec '81' was approximate. "
                       "Denominator=75."),
    "verification_eligible_denominator": verif_eligible,
    "verification_eligible_owners": sorted(eligible_owners),
    "architecture_external_owned": arch_external,
    "owner_distribution": owner_dist,
    "domain_distribution": domain_dist,
    "e2e_scenario_ids": [s["scenario_id"] for s in e2es],
    "work_package_ids": [wp["package_id"] for wp in wps],
    "disjoint_write_sets": disjoint,
    "threshold_conflicts": [],
    "unresolved_contradictions": [],
    "boundary_notes": {
        "M11": ("PARTIAL-FAIL-CLOSED: only frozen 9-state lifecycle, CRC9, replay(>=512 sat), "
                "768-bit PAIF alloc, fail-closed behavior verifiable. OI-HIPI-002/003/004 "
                "(Flit/PAIF layout, ARQ, PHY) owner=architecture (downstream), NOT dynamic. "
                "Business traffic must not reach OPERATIONAL."),
        "M17_M18": ("PARAMETERIZED-EVIDENCE-PENDING (DFT_PROFILE_EVIDENCE_VALID=0): verify WIDTH=1 "
                    "+ representative non-1 param + LOCKED-lifecycle scan/MBIST blocking. "
                    "DFT-chain-width / multi-die topology owner=architecture. Defaults are NOT "
                    "DFT closure."),
        "frozen_gpgpu": "EXC-FROZEN-GPGPU-CORE: excluded from coverage denominator (integration boundary only).",
        "dram_mem1g_4h": "DRAM MEM1G_4H behavioral blackbox; geometry/TSV/capacity frozen; TB-only edits.",
    },
    "external_evidence_owners": {
        "DFT": "architecture/dft_signoff",
        "PPA": "synthesis/pd_signoff",
        "PKG": "architecture/pkg_signoff",
        "PERF-MODEL": "architecture/perf_model",
        "PHY_SI_PI": "pd_signoff",
    },
}
(OUT / "contract_diagnostics.json").write_text(
    json.dumps(diag, indent=2, ensure_ascii=False) + "\n")

# --- verification_plan.md (deterministic render) ---
md = [
    "# Verification Plan — gpgpu_chiplets",
    "",
    "- run_tag: %s" % RUN_TAG,
    "- profile: %s" % PROFILE_ID,
    "- plan_id: %s" % plan.get("plan_id", ""),
    "- rtl_candidate_id: %s" % RTL_CAND,
    "",
    "## Coverage Goals (frozen-core-excluded denominator)",
    "",
    "| Metric | Target |",
    "|--------|--------|",
]
for cg in cov:
    md.append("| %s | %s%% |" % (cg.get("metric", ""), cg.get("target", "")))
md += ["", "## Work Packages (disjoint write-sets: %s)" % disjoint, ""]
for wp in wps:
    md.append("### %s" % wp["package_id"])
    md.append("- scope: %s" % wp.get("scope", ""))
    md.append("- change_authority: %s" % wp.get("change_authority", ""))
    for ws in wp.get("write_scope", []):
        md.append("  - write: %s" % ws)
md += ["", "## E2E Scenarios (%d)" % len(e2es), ""]
for sc in e2es:
    md.append("- **%s**: %s" % (sc["scenario_id"], sc.get("description", "")))
md += ["", "## Requirements (75 total, 0 verified, 0 closed — mapping != closure)", "",
       "verification-eligible (dynamic+formal+coverage): %d | architecture-external: %d" % (
           verif_eligible, arch_external), "",
       "| Req ID | Domain | Owner |", "|--------|--------|-------|"]
for r in reqs:
    md.append("| %s | %s | %s |" % (r["req_id"], r.get("domain", ""), r["evidence_owner"]))
(OUT / "verification_plan.md").write_text("\n".join(md) + "\n")

# --- verif_contract_report.json ---
plan_sha = sha256f(OUT / "verification_plan.json")
wp_sha = sha256f(OUT / "verification_work_packages.json")
seed_sha = sha256f(OUT / "seed.json")
tr_sha = sha256f(OUT / "traceability.json")
prof_sha = sha256f(OUT / "profile.json")
rtlmf = BASE / "designs/gpgpu_chiplets/rtl/rtl_source_manifest.json"
rtlmf_sha = sha256f(rtlmf)
masf = BASE / "designs/gpgpu_chiplets/mas/mas.json"
mas_sha = sha256f(masf)
verif_cand_id = "VER-C-" + hashlib.sha256(
    (plan["plan_id"] + RTL_CAND + PROFILE_ID + RUN_TAG).encode()).hexdigest()[:12].upper()

all_mapped = mapped_count == len(reqs) and len(reqs) == 75
stat = "passed" if (all_mapped and len(e2es) == 6 and len(wps) == 6 and disjoint) else "failed"

report = {
    "schema_version": "1.0",
    "artifact_type": "verif_contract_report",
    "design_name": "gpgpu_chiplets",
    "flow_id": FLOW_ID,
    "run_tag": RUN_TAG,
    "stage": "contract",
    "status": stat,
    "evidence_grade": "prompt-asserted",
    "candidate": {
        "verif_candidate_id": verif_cand_id,
        "rtl_candidate_id": RTL_CAND,
        "candidate_build_id": plan_sha,
        "source_manifest_sha256": rtlmf_sha,
        "testbench_revision": None,
    },
    "engine": {
        "requested": "deterministic",
        "actual": "deterministic",
        "version": "1.0",
        "resolved_path": None,
        "capability_probe_id": None,
    },
    "provenance": {
        "rtl_set_id": RTL_CAND,
        "profile_id": PROFILE_ID,
        "plan_id": plan["plan_id"],
        "testbench_set_id": None,
        "property_set_id": None,
        "coverage_model_set_id": None,
        "capability_manifest_id": None,
        "waiver_ledger_id": None,
    },
    "inputs": [
        {"path": "designs/gpgpu_chiplets/mas/mas.json", "sha256": mas_sha, "role": "mas"},
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/traceability.json",
         "sha256": tr_sha, "role": "traceability"},
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/seed.json",
         "sha256": seed_sha, "role": "plan_seed"},
        {"path": "designs/gpgpu_chiplets/rtl/rtl_source_manifest.json",
         "sha256": rtlmf_sha, "role": "rtl_manifest"},
        {"path": PROFILE_REL, "sha256": prof_sha, "role": "profile"},
    ],
    "outputs": [
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/verification_plan.json",
         "sha256": plan_sha, "role": "plan"},
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/verification_work_packages.json",
         "sha256": wp_sha, "role": "work_packages"},
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/requirement_verification_map.json",
         "sha256": sha256f(OUT / "requirement_verification_map.json"), "role": "req_map"},
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/contract_diagnostics.json",
         "sha256": sha256f(OUT / "contract_diagnostics.json"), "role": "diagnostics"},
        {"path": "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract/verification_plan.md",
         "sha256": sha256f(OUT / "verification_plan.md"), "role": "plan_render"},
    ],
    "metrics": {
        "requirement_map_complete": all_mapped,
        "work_package_count": len(wps),
        "unresolved_contradictions": [],
        "threshold_conflicts": [],
        "profile_id": PROFILE_ID,
        "verification_eligible_denominator": verif_eligible,
        "architecture_external_owned": arch_external,
        "e2e_count": len(e2es),
        "disjoint_write_sets": disjoint,
    },
    "attempt": {"stage_attempt": 1, "verif_iteration": 1},
    "lesson_candidates": [],
    "run_manifest": None,
}
(OUT / "verif_contract_report.json").write_text(
    json.dumps(report, indent=2, ensure_ascii=False) + "\n")

print("status:", stat)
print("verif_candidate_id:", verif_cand_id)
print("plan_id:", plan["plan_id"])
print("reqs:", len(reqs), "mapped:", mapped_count, "verif_eligible:", verif_eligible,
      "arch_external:", arch_external)
print("owner_distribution:", owner_dist)
print("work_packages:", len(wps), "disjoint:", disjoint, "e2e:", len(e2es))
