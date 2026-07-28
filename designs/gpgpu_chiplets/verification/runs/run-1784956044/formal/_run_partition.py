#!/usr/bin/env python3
"""Dispatch one FPV partition via jg -fpv -batch, with external wall-clock watchdog.
- clears proxy env in subprocess only (via run_jg_clean_proxy.py)
- setsid + process-group SIGTERM/SIGKILL after WATCHDOG_S
- unique jg project per partition: fpv_proj_c31r3_<partition>
- writes logs/<partition>.jg.log + run rc
"""
import os, sys, time, signal, subprocess, json, shutil
RUN = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal"
JG = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"
WRAPPER = f"{RUN}/run_jg_clean_proxy.py"
PY = sys.executable
WATCHDOG_S = 1800

def run(partition, tcl_name="fpv.tcl", proj_suffix=None, extra_tcl_args=None):
    pdir = f"{RUN}/{partition}"
    proj = proj_suffix or f"fpv_proj_c31r3_{partition.lower()}"
    logf = f"{pdir}/logs/{partition}.jg.log"
    tcl_path = f"{pdir}/{tcl_name}"
    # remove stale jg project to force fresh session
    stale = f"{pdir}/{proj}"
    if os.path.exists(stale):
        shutil.rmtree(stale, ignore_errors=True)
    # jg -fpv -batch -no_wait -tcl <tcl>; working dir = pdir so the proj lands there
    cmd = [PY, WRAPPER, JG, "-fpv", "-batch", "-no_wait", "-tcl", tcl_path,
           "-proj", stale]
    if extra_tcl_args:
        cmd += extra_tcl_args
    print(f"[{partition}] dispatch: {' '.join(cmd[:6])}... proj={stale}", flush=True)
    start = time.time()
    # new session so we can kill the whole group
    with open(logf, "w") as lg:
        proc = subprocess.Popen(cmd, cwd=pdir, stdout=lg, stderr=subprocess.STDOUT,
                                start_new_session=True, text=True)
        # Watchdog loop
        rc = None
        while rc is None:
            try:
                rc = proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                elapsed = time.time() - start
                if elapsed > WATCHDOG_S:
                    print(f"[{partition}] WATCHDOG hit at {elapsed:.0f}s -> SIGTERM pgid {proc.pid}", flush=True)
                    try: os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
                    except ProcessLookupError: pass
                    time.sleep(5)
                    try: os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
                    except ProcessLookupError: pass
                    proc.wait(timeout=10)
                    rc = -1
                    break
        elapsed = time.time() - start
    rc_record = {"partition": partition, "process_rc": rc, "elapsed_s": round(elapsed,1),
                 "watchdog_s": WATCHDOG_S, "watchdog_fired": (rc == -1),
                 "jg_proj": stale, "log": logf}
    with open(f"{pdir}/logs/_dispatch.json","w") as f: json.dump(rc_record, f, indent=2)
    print(f"[{partition}] DONE rc={rc} elapsed={elapsed:.0f}s watchdog_fired={rc==-1}", flush=True)
    return rc_record

if __name__ == "__main__":
    partition = sys.argv[1]
    tcl_name = sys.argv[2] if len(sys.argv) > 2 else "fpv.tcl"
    proj_suffix = sys.argv[3] if len(sys.argv) > 3 else None
    rec = run(partition, tcl_name, proj_suffix)
    print(json.dumps(rec))
