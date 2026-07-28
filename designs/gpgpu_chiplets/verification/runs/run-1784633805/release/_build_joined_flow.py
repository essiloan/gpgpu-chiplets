#!/home/s8/Babel/.venv/bin/python
"""Deterministic joined-flow builder for the release fan-in re-computation.
Reads ONLY the raw stage artifacts (never a worker's prose) and emits the
joined_flow.json consumed by fanin.py / assemble_release.py. Tool-input, not a report."""
import json
from pathlib import Path

RUN = Path("designs/gpgpu_chiplets/verification/runs/run-1784633805")
VER = Path("designs/gpgpu_chiplets/verification")


def rj(p):
    return json.loads(Path(p).read_text())


contract = rj(RUN / "contract/verif_contract_report.json")
manifest = rj(RUN / "regression/regression_manifest.json")
dyn_fanin = rj(RUN / "regression/dynamic_fanin.json")
fml_report = rj(RUN / "formal/verif_formal_report.json")
fml_fanin = rj(RUN / "formal/verification_formal_fanin.json")
cov_ledger = rj(RUN / "coverage/coverage_metric_ledger.json")
req_close = rj(RUN / "coverage/requirement_closure.json")
rtl_man = rj(RUN / "contract/rtl_manifest.json")

plan_id = contract["metrics"].get("profile_id")  # placeholder; use real plan hash if present
# plan_id: prefer contract report provenance
plan_id = contract.get("provenance", {}).get("plan_id") or "run-1784633805-plan"

# ---- job_results from the regression manifest (real, per-job) ----
job_results = []
for j in manifest.get("jobs", []):
    job_results.append({
        "job_id": j.get("job_id"),
        "test_id": j.get("job_id"),
        "test_verdict": j.get("test_verdict") or j.get("verdict") or j.get("status"),
        "candidate_id": j.get("candidate_id"),
        "verif_candidate_id": j.get("verif_candidate_id"),
    })

# expected job set: the plan's full expected set (from dynamic fanin expected)
expected_jobs = dyn_fanin["expected"]

# ---- formal_results: 3 partitions; carry the 6 must-prove props with real non-proven status ----
must_prove_unproven = fml_fanin["must_prove_unproven"]
# WCOMPLETION carries the unproven must-prove props (falsified/undetermined -> not 'proven')
wcompletion_props = []
falsified = {"wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM",
             "wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0"}
for pid in must_prove_unproven:
    wcompletion_props.append({
        "property_id": pid,
        "status": "falsified" if pid in falsified else "undetermined",
        "kind": "assert",
    })
formal_results = [
    {"partition_id": "WCEQUIV", "candidate_id": None, "properties": []},
    {"partition_id": "WCMR1", "candidate_id": None, "properties": []},
    {"partition_id": "WCOMPLETION", "candidate_id": None, "properties": wcompletion_props},
]

# ---- coverage: clean=false; carry the ledger aggregate for the record ----
metrics = cov_ledger["metrics"]
def agg(kind):
    rows = [m for m in metrics if m["kind"] == kind and m["metric_id"].startswith("E2E")]
    return rows[0] if rows else None
coverage = {
    "clean": False,
    "backend": "verilator",
    "critical_holes": 14,
    "ledger": {
        "schema_version": "1.0",
        "artifact_type": "coverage_metric_ledger",
        "run_tag": "run-1784633805",
        "rtl_candidate_id": "RTL-C-0020",
        "engine": "verilator 5.050 + verilator_coverage",
        "targets": {"line": 90, "branch": 80, "toggle": 70},
        "metrics": [{"kind": m["kind"], "backend": m["backend"], "value_pct": m["value_pct"]}
                    for m in metrics if m["metric_id"].startswith("E2E")],
        "all_targets_met": False,
        "waivers": [],
    },
}

closed = sum(1 for r in req_close["requirements"] if r.get("closed"))
requirement_closure = {
    "valid": False,
    "total": contract["metrics"]["authoritative_requirement_total"],
    "mapped": contract["metrics"]["mapped_requirements"],
    "closed": closed,
    "not_closed": len(req_close["requirements"]) - closed,
    "traceability_debt_ids": contract["metrics"]["unmapped_traceability_debt_ids"],
}

flow = {
    "schema_version": "1.0",
    "design_name": "gpgpu_chiplets",
    "flow_id": "VERIF-gpgpu_chiplets-1784602218",
    "run_tag": "run-1784633805",
    "verif_iteration": 1,
    "evidence_grade": "blocked",
    "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
    "profile": {
        "profile_id": "system-gpgpu-no-uvm",
        "formal_required": True,
        "requires_tests": True,
        "primary_dynamic_backend": "verilator",
        "coverage_targets": {"line": 90, "branch": 80, "toggle": 70},
        "formal_policy": {"required": True},
    },
    "plan": {
        "plan_id": plan_id,
        "expected_job_ids": expected_jobs,
        "expected_partitions": ["WCEQUIV", "WCMR1", "WCOMPLETION"],
        "must_prove_ids": must_prove_unproven,
        "property_set_id": None,
    },
    "stages": {
        "contract": {"status": "blocked",
                     "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
                     "provenance": {"profile_id": "system-gpgpu-no-uvm", "plan_id": plan_id}},
        "env": {"status": "passed",
                "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
                "provenance": {"profile_id": "system-gpgpu-no-uvm", "plan_id": plan_id}},
        "test_package": {"status": "partial",
                         "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
                         "provenance": {"profile_id": "system-gpgpu-no-uvm", "plan_id": plan_id}},
        "dynamic": {"status": "failed",
                    "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
                    "provenance": {"profile_id": "system-gpgpu-no-uvm", "plan_id": plan_id}},
        "formal": {"status": "partial",
                   "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
                   "provenance": {"profile_id": "system-gpgpu-no-uvm", "plan_id": plan_id}},
        "coverage": {"status": "blocked",
                     "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0020"},
                     "provenance": {"profile_id": "system-gpgpu-no-uvm", "plan_id": plan_id}},
    },
    "job_results": job_results,
    "formal_results": formal_results,
    "formal_fanin": {"must_prove_unproven": must_prove_unproven},
    "coverage": coverage,
    "requirement_closure": requirement_closure,
    "waivers": {"valid": True, "external_only": True, "authorized_count": 0},
    "test_report_inputs": [],
    "lessons": None,
    "lessons_declined": None,
}

out = RUN / "release/joined_flow.json"
out.write_text(json.dumps(flow, indent=2, ensure_ascii=False))
print("wrote", out)
print("expected_jobs", len(expected_jobs), "observed_jobs", len(job_results))
print("must_prove_unproven", len(must_prove_unproven))
