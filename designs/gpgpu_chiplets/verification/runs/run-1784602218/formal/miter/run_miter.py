#!/home/s8/Babel/.venv/bin/python
import json, sys, os, pathlib
sys.path.insert(0, "/home/s8/Babel/.claude/scripts/verification")
import job_runner  # type: ignore
BASE="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter"
JG="/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
PROXY="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/run_jg_clean_proxy.py"
def main():
    job_name = sys.argv[1]; proj_subdir = sys.argv[2]
    tcl_path = os.path.abspath(sys.argv[3])
    timeout_s = int(sys.argv[4]) if len(sys.argv) > 4 else 900
    proj = f"{BASE}/{proj_subdir}"
    job_logs = f"{BASE}/{proj_subdir}_job_logs"
    os.makedirs(job_logs, exist_ok=True)
    cmd = ["/home/s8/Babel/.venv/bin/python", PROXY, JG,
           "-fpv","-batch","-no_wait","-proj",proj,"-tcl",tcl_path]
    spec = {"job_id":job_name,"test_id":f"{job_name}-RTL-C-0018-miter",
            "backend":"jaspergold","candidate_id":"RTL-C-0018",
            "command":cmd,"timeout_s":timeout_s}
    print(f"[miter] job={job_name} timeout={timeout_s}s")
    r = job_runner.run_job(job=spec, run_root=pathlib.Path(job_logs),
                           required_outputs=None, env_allowlist=None)
    pathlib.Path(f"{BASE}/{job_name}_result.json").write_text(json.dumps(r, indent=2, default=str))
    print(f"[miter] rc={r.get('process_return_code')} verdict={r.get('result',{}).get('test_verdict')}")
if __name__ == "__main__":
    main()
