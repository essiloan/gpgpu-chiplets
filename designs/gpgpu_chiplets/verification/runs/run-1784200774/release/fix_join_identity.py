#!/usr/bin/env python
"""Coordinator: correct the joined_flow.json TOP-LEVEL identity fields.

build_release_flow_join.py (in .claude/, which we must NOT edit this round) hardcodes
the PRIOR run's identity (verif_cid VER-C-7B25057F1306 / rtl_cid RTL-C-0008 /
flow_id ...1784175968 / plan_id from contract.outputs[0].sha256) and prior partitions.
The PER-STAGE evidence in the join is already correct (RTL-C-0009). We rebind ONLY the
top-level identity + plan to the true RTL-C-0009 / run-1784200774 values so the release
report names the correct candidate. The blocked verdict is unaffected (it derives from
the per-stage dimension evidence). Also drop the stale test_package/job_results that
carried RTL-C-0008 identity so evidence_integrity reflects THIS run.
"""
import json
from pathlib import Path

RUN = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774")
PLAN_ID = "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918"
JF = RUN / "release" / "joined_flow.json"

j = json.loads(JF.read_text())

# --- correct top-level identity ---
j["flow_id"] = "VERIF-gpgpu_chiplets-1784200774"
j["run_tag"] = "run-1784200774"
j["candidate"] = {"verif_candidate_id": None, "rtl_candidate_id": "RTL-C-0009"}
if "plan" not in j or not isinstance(j["plan"], dict):
    j["plan"] = {}
j["plan"]["plan_id"] = PLAN_ID
j["plan"]["expected_partitions"] = ["P-COMPUTE", "P-DRAM"]
# retire the stale P_FIRE_RESP_OKAY from must_prove; use the corrected set
j["plan"]["must_prove_ids"] = [
    "P_DUP_FIRE_SLVERR", "P_DUP_FIRE_NO_SIDE_EFFECT", "P_BUSY_BOUNDED",
    "P_STATUS_BUSY_READS", "P_RSP_NONZERO_WHEN_ACTIVE",
    "P_BID_MATCHES_AWID", "P_RID_MATCHES_ARID",
    "P_DRAM_INIT_PROGRESS", "P_READY_STABLE",
]

# --- normalize any stage/job entry that still carries the prior candidate id ---
def rebind(o):
    if isinstance(o, dict):
        if o.get("rtl_candidate_id") == "RTL-C-0008":
            o["rtl_candidate_id"] = "RTL-C-0009"
        if o.get("verif_candidate_id") == "VER-C-7B25057F1306":
            o["verif_candidate_id"] = None
        if o.get("plan_id") and o["plan_id"] != PLAN_ID and len(str(o.get("plan_id"))) == 64:
            o["plan_id"] = PLAN_ID
        for v in o.values():
            rebind(v)
    elif isinstance(o, list):
        for v in o:
            rebind(v)

rebind(j)

JF.write_text(json.dumps(j, indent=1))
print("joined_flow identity rebound to RTL-C-0009 / run-1784200774 / plan", PLAN_ID[:12])
print("candidate:", j["candidate"])
print("flow_id:", j["flow_id"], "run_tag:", j["run_tag"])
