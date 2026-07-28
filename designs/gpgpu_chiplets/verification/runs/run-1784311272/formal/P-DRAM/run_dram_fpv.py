#!/home/s8/Babel/.venv/bin/python
"""run_dram_fpv.py — Launch the P-DRAM FPV job (RTL-C-0012, run-1784311272).

VERIF-gpgpu_chiplets-1784311272 / candidate RTL-C-0012 / digest d-c653360bc1ee1e671e180ebb

Sequence:
  1. Run miter to re-confirm M15 control-projection equivalence for RTL-C-0012.
  2. Run main FPV with abstraction (9 must-prove properties).

Proxy sanitation: run_jg_clean_proxy.py clears lowercase proxy env vars in the jg
subprocess only (per jaspergold_proxy_sanitation memory note / run-1784200774).
"""
from __future__ import annotations
import json
import sys
import os
import pathlib

sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore

FORMAL_DIR = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM"
JOB_LOGS_MITER = FORMAL_DIR + "/miter_proj_job_logs"
JOB_LOGS_FPV   = FORMAL_DIR + "/job_logs"
os.makedirs(JOB_LOGS_MITER, exist_ok=True)
os.makedirs(JOB_LOGS_FPV,   exist_ok=True)

# ---- Step 1: Re-run miter for RTL-C-0012 ----
print("[run_dram_fpv] Step 1: running miter to re-confirm abstraction for RTL-C-0012 ...")
miter_spec = json.loads(
    open(FORMAL_DIR + "/miter/fpv_miter_job.json").read()
)
if "test_id" not in miter_spec:
    miter_spec["test_id"] = miter_spec["job_id"]

miter_result = job_runner.run_job(
    job=miter_spec,
    run_root=pathlib.Path(JOB_LOGS_MITER),
    required_outputs=None,
    env_allowlist=None,
)
miter_out = pathlib.Path(FORMAL_DIR + "/fpv-P-DRAM-miter_result.json")
miter_out.write_text(json.dumps(miter_result, indent=2, default=str))
print(f"[run_dram_fpv] miter result: rc={miter_result.get('process_return_code')} verdict={miter_result.get('test_verdict')}")

# ---- Step 2: Run main FPV ----
print("[run_dram_fpv] Step 2: launching main FPV (9 must-prove properties) ...")
job_spec = json.loads(open(FORMAL_DIR + "/fpv_job.json").read())
if "test_id" not in job_spec:
    job_spec["test_id"] = job_spec["job_id"]

print(f"[run_dram_fpv] job_id={job_spec['job_id']} timeout_s={job_spec.get('timeout_s')}")
print(f"[run_dram_fpv] command={job_spec['command']}")

fpv_result = job_runner.run_job(
    job=job_spec,
    run_root=pathlib.Path(JOB_LOGS_FPV),
    required_outputs=None,
    env_allowlist=None,
)

job_out = pathlib.Path(FORMAL_DIR + "/job_result.json")
job_out.write_text(json.dumps(fpv_result, indent=2, default=str))
print(f"[run_dram_fpv] job_result.json written: rc={fpv_result.get('process_return_code')}")
print(json.dumps(fpv_result, indent=2, default=str))
