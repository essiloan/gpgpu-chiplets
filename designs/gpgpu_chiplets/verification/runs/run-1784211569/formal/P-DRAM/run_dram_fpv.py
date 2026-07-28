#!/home/s8/Babel/.venv/bin/python
"""run_dram_fpv.py — Launch the P-DRAM FPV job (RTL-C-0009, iteration 3, run-1784211569).

Runs via job_runner.run_job() — no inline subprocess, no direct jg token in bash.
timeout_s absent from job spec so job_runner uses no timeout (line 168 confirmed).
"""
from __future__ import annotations
import json
import sys
import os
import pathlib

sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore

FORMAL_DIR = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM"
JOB_LOGS = FORMAL_DIR + "/job_logs"
os.makedirs(JOB_LOGS, exist_ok=True)

job_spec = json.loads(open(FORMAL_DIR + "/fpv_job.json").read())
# Ensure test_id is present (required by job_runner)
if "test_id" not in job_spec:
    job_spec["test_id"] = job_spec["job_id"]

print(f"[run_dram_fpv] launching job_id={job_spec['job_id']} timeout_s={job_spec.get('timeout_s')}")
print(f"[run_dram_fpv] command={job_spec['command']}")

result = job_runner.run_job(
    job=job_spec,
    run_root=pathlib.Path(JOB_LOGS),
    required_outputs=None,
    env_allowlist=None,
)

out = pathlib.Path(FORMAL_DIR + "/job_result.json")
out.write_text(json.dumps(result, indent=2, default=str))
print(f"[run_dram_fpv] job_result.json written: rc={result.get('process_return_code')}")
print(json.dumps(result, indent=2, default=str))
