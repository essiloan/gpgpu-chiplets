#!/usr/bin/env python3
"""C31-R4 driver: dispatch one FPV partition via jg -fpv -batch, with external wall-clock watchdog.
- clears proxy env in subprocess only (via run_jg_clean_proxy.py)
- setsid + process-group SIGTERM/SIGKILL after WATCHDOG_S
- unique jg project per partition: fpv_proj_c31r4_<partition>
- writes logs/<partition>.jg.log + run rc
- Run tag: run-1784968458 (current round; canonical bytes carry C31 sha 57b495c7 for M08 wrapper)
"""
import os, sys, time, signal, subprocess, json, shutil
RUN = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal"
JG = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
WRAPPER = f"{RUN}/run_jg_clean_proxy.py"
PY = sys.executable
WATCHDOG_S = int(os.environ.get("FPV_WATCHDOG_S", "3600"))

def run(partition, tcl_name="fpv.tcl", proj_suffix=None, watchdog_s=None):
    pdir = f"{RUN}/{partition}"
    proj = proj_suffix or f"fpv_proj_c31r4_{partition.lower()}"
    logf = f"{pdir}/logs/{partition}.jg.log"
    tcl_path = f"{pdir}/{tcl_name}"
    wd = watchdog_s or WATCHDOG_S
    stale = f"{pdir}/{proj}"
    if os.path.exists(stale):
        shutil.rmtree(stale, ignore_errors=True)
    os.makedirs(f"{pdir}/logs", exist_ok=True)
    cmd = [PY, WRAPPER, JG, "-fpv", "-batch", "-no_wait", "-tcl", tcl_path,
           "-proj", stale]
    print(f"[{partition}] dispatch: jg -fpv -batch ... proj={stale} wd={wd}s", flush=True)
    start = time.time()
    with open(logf, "w") as lg:
        proc = subprocess.Popen(cmd, cwd=pdir, stdout=lg, stderr=subprocess.STDOUT,
                                start_new_session=True, text=True)
        rc = None
        while rc is None:
            try:
                rc = proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                elapsed = time.time() - start
                if elapsed > wd:
                    print(f"[{partition}] WATCHDOG hit at {elapsed:.0f}s -> SIGTERM pgid {proc.pid}", flush=True)
                    try: os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
                    except ProcessLookupError: pass
                    time.sleep(5)
                    try: os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
                    except ProcessLookupError: pass
                    try: proc.wait(timeout=10)
                    except subprocess.TimeoutExpired: pass
                    rc = -1
                    break
        elapsed = time.time() - start
    rc_record = {"partition": partition, "process_rc": rc, "elapsed_s": round(elapsed,1),
                 "watchdog_s": wd, "watchdog_fired": (rc == -1),
                 "jg_proj": stale, "log": logf,
                 "verif_candidate_id": "RTL-C-0031",
                 "run_tag": "run-1784968458",
                 "candidate_digest": "d-463c2bdeef690e42ff2d7719"}
    with open(f"{pdir}/logs/_dispatch.json","w") as f: json.dump(rc_record, f, indent=2)
    print(f"[{partition}] DONE rc={rc} elapsed={elapsed:.0f}s watchdog_fired={rc==-1}", flush=True)
    return rc_record

if __name__ == "__main__":
    partition = sys.argv[1]
    tcl_name = sys.argv[2] if len(sys.argv) > 2 else "fpv.tcl"
    proj_suffix = sys.argv[3] if len(sys.argv) > 3 else None
    wd = sys.argv[4] if len(sys.argv) > 4 else None
    rec = run(partition, tcl_name, proj_suffix, int(wd) if wd else None)
    print(json.dumps(rec))
