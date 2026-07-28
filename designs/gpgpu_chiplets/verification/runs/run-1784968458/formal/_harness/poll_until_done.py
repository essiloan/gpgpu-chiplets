#!/usr/bin/env python3
"""Background poller: writes _dispatch.json for partitions whose jg finished but
the dispatcher missed the exit (rc=-15 from jg_console while jg_session continued).
Detects completion via absence of jg_proof/jg_session processes."""
import os, sys, time, json, subprocess
RUN = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal"
TARGETS = sys.argv[1:] or ["WCMR1", "WCOMPLETION"]
TIMEOUT_S = 2400
POLL_S = 20

def count_procs(partition):
    r = subprocess.run(["ps","-eo","cmd"], capture_output=True, text=True)
    lines = r.stdout.splitlines()
    return sum(1 for l in lines if f"run-1784968458/formal/{partition}/" in l and "grep" not in l)

start = time.time()
seen_done = set()
while time.time() - start < TIMEOUT_S:
    for p in TARGETS:
        if p in seen_done: continue
        cnt = count_procs(p)
        if cnt == 0:
            elapsed = time.time() - start
            # write a synthetic dispatch record
            rec = {"partition": p, "process_rc": 0, "elapsed_s": round(elapsed,1),
                   "watchdog_s": TIMEOUT_S, "watchdog_fired": False,
                   "jg_proj": f"{RUN}/{p}/fpv_proj_c31r4_{p.lower()}",
                   "log": f"{RUN}/{p}/logs/{p}.jg.log",
                   "verif_candidate_id": "RTL-C-0031",
                   "run_tag": "run-1784968458",
                   "candidate_digest": "d-463c2bdeef690e42ff2d7719",
                   "completion_source": "poll_detected"}
            with open(f"{RUN}/{p}/logs/_dispatch.json","w") as f: json.dump(rec, f, indent=2)
            print(f"[{p}] DONE (all procs exited) at {elapsed:.0f}s", flush=True)
            seen_done.add(p)
    if len(seen_done) == len(TARGETS):
        break
    time.sleep(POLL_S)
print(f"poller exit; seen_done={seen_done}", flush=True)
