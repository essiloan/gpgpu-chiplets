#!/home/s8/Babel/.venv/bin/python
"""Launch the 3 Phase-2 replays in parallel as detached setsid processes."""
import os, signal, subprocess, sys, time
from pathlib import Path

JG = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"

replays = [
    ("FIREWALL/fpv_proj_c31r5_drt_replay", "fpv_replay_drt.tcl"),
    ("M13HIPI/fpv_proj_c31r5_p1_replay", "fpv_replay_p1.tcl"),
    ("FIREWALL/fpv_proj_c31r5_sep_m0_replay", "fpv_replay_sep_m0.tcl"),
]
root = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal")

# Clean env
clean_env = {k: v for k, v in os.environ.items()
             if k.lower() not in ("http_proxy", "https_proxy", "all_proxy",
                                  "ftp_proxy", "no_proxy")}
pids = []
for sub, tcl in replays:
    proj = root / sub
    tcl_path = proj / tcl
    out = proj / "jg.out"
    cmd = [JG, "-fpv", "-batch", "-no_wait", "-proj", str(proj), "-tcl", str(tcl_path)]
    with open(out, "wb") as fh:
        proc = subprocess.Popen(cmd, env=clean_env, cwd=str(proj),
                                stdout=fh, stderr=subprocess.STDOUT,
                                start_new_session=True)
    pids.append((sub, proc.pid))
    print(f"launched {sub} pid={proc.pid}")

print("PIDS:", pids)
