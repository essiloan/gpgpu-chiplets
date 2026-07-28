#!/home/s8/Babel/.venv/bin/python
"""run_pcompute_fpv.py — run the 7 P-COMPUTE must-prove on RTL-C-0012 (run-1784311272).
RTL scope: gpgpu_subsystem_wrapper — IDENTICAL to RTL-C-0009; only dram_stack_controller.sv changed.
"""
from __future__ import annotations
import json, sys, os, pathlib
sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore

BASE = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal"
PC = BASE + "/P-COMPUTE"
JG = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
PROXY = PC + "/run_jg_clean_proxy.py"

def main():
    proj = f"{PC}/pcompute_proj"
    job_logs = f"{PC}/pcompute_job_logs"
    os.makedirs(job_logs, exist_ok=True)
    job_spec = {
        "job_id": "fpv-P-COMPUTE-RTL-C-0012",
        "test_id": "P-COMPUTE-RTL-C-0012",
        "backend": "jaspergold",
        "candidate_id": "RTL-C-0012",
        "timeout_s": 1900,
        "command": [
            "/home/s8/Babel/.venv/bin/python", PROXY, JG,
            "-fpv", "-batch", "-no_wait",
            "-proj", proj,
            "-tcl", f"{PC}/fpv.tcl",
        ],
    }
    print(f"[run_pcompute_fpv] launching {job_spec['job_id']}")
    result = job_runner.run_job(job=job_spec, run_root=pathlib.Path(job_logs),
                                required_outputs=None, env_allowlist=None)
    pathlib.Path(f"{PC}/job_result.json").write_text(json.dumps(result, indent=2, default=str))
    print(f"[run_pcompute_fpv] rc={result.get('process_return_code')}")

if __name__ == "__main__":
    main()
