#!/home/s8/Babel/.venv/bin/python
"""run_fpv.py -- launch a WCOMPLETION FPV job via sanctioned job_runner + clean-proxy.
Usage: run_fpv.py <job_name> <proj_subdir> <tcl_path> [timeout_s]
"""
from __future__ import annotations
import json, sys, os, pathlib
sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore
BASE="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION"
JG="/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
PROXY=BASE+"/run_jg_clean_proxy.py"
def main():
    job_name = sys.argv[1]
    proj_subdir = sys.argv[2]
    tcl_path = os.path.abspath(sys.argv[3])
    timeout_s = int(sys.argv[4]) if len(sys.argv) > 4 else 3600
    proj = f"{BASE}/{proj_subdir}"
    job_logs = f"{BASE}/{proj_subdir}_job_logs"
    os.makedirs(job_logs, exist_ok=True)
    cmd = ["/home/s8/Babel/.venv/bin/python", PROXY, JG,
           "-fpv", "-batch", "-no_wait", "-proj", proj, "-tcl", tcl_path]
    job_spec = {"job_id": job_name, "test_id": f"{job_name}-RTL-C-0018",
                "backend": "jaspergold", "candidate_id": "RTL-C-0018",
                "command": cmd, "timeout_s": timeout_s}
    print(f"[run_fpv] job={job_name} tcl={tcl_path} timeout={timeout_s}s")
    result = job_runner.run_job(job=job_spec, run_root=pathlib.Path(job_logs),
                                required_outputs=None, env_allowlist=None)
    out = pathlib.Path(f"{BASE}/{job_name}_result.json")
    out.write_text(json.dumps(result, indent=2, default=str))
    print(f"[run_fpv] {out} rc={result.get('process_return_code')} "
          f"verdict={result.get('result', {}).get('test_verdict')}")
if __name__ == "__main__":
    main()
