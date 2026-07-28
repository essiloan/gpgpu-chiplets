#!/home/s8/Babel/.venv/bin/python
"""run_mutation_fpv.py — Launch mutation test for P-DRAM (RTL-C-0009, run-1784211569).

Expected result: P_DRAM_INIT_PROGRESS falsified (proves property has teeth).
Short timeout per property (600s) — CEX found fast once the guard is removed.
"""
from __future__ import annotations
import json
import sys
import os
import pathlib

sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore

MUTATION_DIR = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation"
FORMAL_DIR = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal"
JOB_LOGS = MUTATION_DIR + "/job_logs"
os.makedirs(JOB_LOGS, exist_ok=True)

job_spec = {
    "job_id": "fpv-P-DRAM-mutation",
    "test_id": "P-DRAM-mutation-RTL-C-0009",
    "backend": "jaspergold",
    "candidate_id": "RTL-C-0009-MUTANT",
    "command": [
        "/home/s8/Babel/.venv/bin/python",
        FORMAL_DIR + "/run_jg_clean_proxy.py",
        "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg",
        "-fpv", "-batch", "-no_wait",
        "-proj", MUTATION_DIR + "/jg_proj",
        "-tcl", MUTATION_DIR + "/fpv_mutation.tcl",
    ],
    "timeout_s": 1800,  # 30 min — CEX should appear immediately for mutation
}

print("[mutation] launching P-DRAM mutation test (guard removal, expect P_DRAM_INIT_PROGRESS falsified)")
result = job_runner.run_job(
    job=job_spec,
    run_root=pathlib.Path(JOB_LOGS),
    required_outputs=None,
    env_allowlist=None,
)

out = pathlib.Path(MUTATION_DIR + "/mutation_job_result.json")
out.write_text(json.dumps(result, indent=2, default=str))
print(f"[mutation] rc={result.get('process_return_code')}")
print(json.dumps(result, indent=2, default=str))
