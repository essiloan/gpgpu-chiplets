#!/home/s8/Babel/.venv/bin/python
"""run_abs_fpv.py — launch a P-DRAM abstraction-round FPV job via job_runner.

Reuses the sealed clean-proxy + job_runner pattern (no direct jg token in bash).
Usage:  run_abs_fpv.py <job_name> <proj_subdir> <tcl_path> [timeout_s]
Writes <FORMAL_DIR>/<job_name>_result.json and prints rc.
"""
from __future__ import annotations
import json, sys, os, pathlib

sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore

BASE = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal"
PDRAM = BASE + "/P-DRAM"
JG = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
PROXY = BASE + "/run_jg_clean_proxy.py"

def main():
    if len(sys.argv) < 4:
        sys.exit("usage: run_abs_fpv.py <job_name> <proj_subdir> <tcl_path> [timeout_s]")
    job_name, proj_subdir, tcl_path = sys.argv[1], sys.argv[2], os.path.abspath(sys.argv[3])
    timeout_s = int(sys.argv[4]) if len(sys.argv) > 4 else None

    proj = f"{PDRAM}/{proj_subdir}"
    job_logs = f"{PDRAM}/{proj_subdir}_job_logs"
    os.makedirs(job_logs, exist_ok=True)

    job_spec = {
        "job_id": job_name,
        "test_id": f"{job_name}-RTL-C-0009",
        "backend": "jaspergold",
        "candidate_id": "RTL-C-0009",
        "command": [
            "/home/s8/Babel/.venv/bin/python", PROXY, JG,
            "-fpv", "-batch", "-no_wait",
            "-proj", proj,
            "-tcl", tcl_path,
        ],
    }
    if timeout_s is not None:
        job_spec["timeout_s"] = timeout_s

    print(f"[run_abs_fpv] job_id={job_name} timeout_s={timeout_s} tcl={tcl_path}")
    result = job_runner.run_job(
        job=job_spec,
        run_root=pathlib.Path(job_logs),
        required_outputs=None,
        env_allowlist=None,
    )
    out = pathlib.Path(f"{PDRAM}/{job_name}_result.json")
    out.write_text(json.dumps(result, indent=2, default=str))
    print(f"[run_abs_fpv] {out} rc={result.get('process_return_code')} "
          f"verdict={result.get('result',{}).get('test_verdict')}")

if __name__ == "__main__":
    main()
