#!/usr/bin/env python
"""Coordinator: build the two join-glue files build_release_flow_join.py expects
but which the workers named differently:
  regression/regression_manifest.json  (from the 53 job_result.json + dynamic report)
  formal/fanin_flow.json               (from formal fanin + per-partition results)
Deterministic aggregation of existing valid artifacts. No fabrication.
"""
import json
from pathlib import Path

RUN = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774")
PLAN_ID = "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918"


def load(p):
    p = Path(p)
    return json.loads(p.read_text()) if p.is_file() else None


# ---- regression_manifest.json ----
dyn = load(RUN / "regression" / "verif_dynamic_report.json")
jobs = []
for jf in sorted((RUN / "regression" / "jobs").rglob("*.json")):
    jr = load(jf)
    if not jr:
        continue
    jobs.append({
        "job_id": jr.get("job_id", jf.stem),
        "test_id": jr.get("test_id", jr.get("job_id", jf.stem)),
        "backend": jr.get("backend", "verilator"),
        "package": jr.get("package_id", jr.get("package", "?")),
        "authoritative_verdict": jr.get("test_verdict", jr.get("authoritative_verdict", "unknown")),
        "process_rc": jr.get("sim_rc", jr.get("process_return_code", jr.get("process_rc"))),
        "carry_forward": jr.get("carry_forward", False),
    })

reg_manifest = {
    "schema_version": "1.0",
    "verif_candidate_id": None,
    "rtl_candidate_id": "RTL-C-0009",
    "run_tag": "run-1784200774",
    "flow_id": "VERIF-gpgpu_chiplets-1784200774",
    "design_name": "gpgpu_chiplets",
    "plan_id": PLAN_ID,
    "jobs": jobs,
    "job_count": len(jobs),
}
(RUN / "regression" / "regression_manifest.json").write_text(json.dumps(reg_manifest, indent=1))
print("regression_manifest.json:", len(jobs), "jobs")

# ---- formal/fanin_flow.json ----
ffanin = load(RUN / "formal" / "verification_formal_fanin.json")
freport = load(RUN / "formal" / "verif_formal_report.json")
formal_results = []
for part in ("P-COMPUTE", "P-DRAM"):
    pr = load(RUN / "formal" / part / "verification_formal_result.json")
    if pr:
        formal_results.append(pr)

fanin_flow = {
    "candidate": {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0009"},
    "profile": {"profile_id": "system-gpgpu-no-uvm", "formal_required": True, "requires_tests": True},
    "plan": {
        "plan_id": PLAN_ID,
        "expected_partitions": ["P-COMPUTE", "P-DRAM"],
        "must_prove_ids": (freport or {}).get("metrics", {}).get("must_prove_ids", []),
        "property_set_id": None,
    },
    "stages": {},
    "job_results": [],
    "formal_results": formal_results,
    "fanin": ffanin,
}
(RUN / "formal" / "fanin_flow.json").write_text(json.dumps(fanin_flow, indent=1))
print("fanin_flow.json:", len(formal_results), "partition results, fanin valid=", (ffanin or {}).get("valid"))
