#!/home/s8/Babel/.venv/bin/python
"""run_partition.py -- run one FPV partition under run-1784845705/formal with:
  - proxy env sanitized (lowercase http_proxy/https_proxy/all_proxy cleared) in jg subprocess only
  - external wall-clock watchdog (default 1800s) using setsid + process-group kill
  - per-partition jg project directory
  - captured jg.log + process rc + orphan_count check
Usage: run_partition.py <partition_name> <tcl_path> <partition_dir> [wall_s] [per_prop_s]
"""
import os, sys, signal, subprocess, time, shutil, errno

RUN_ROOT = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal"
PROXY_WRAPPER = os.path.join(RUN_ROOT, "run_jg_clean_proxy.py")
JG_BINARY = "/data/eda_tools/z_cadence/jq26/grid/avs/install/jasper/2026.03/jasper_2026.03/bin/jg"

# env to pass to jg subprocess: clear lowercase proxies (proxy wrapper handles this,
# but we also strip in env for defense in depth).
def make_clean_env():
    env = dict(os.environ)
    for k in ("http_proxy", "https_proxy", "all_proxy",
              "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY",
              "ftp_proxy", "FTP_PROXY", "no_proxy", "NO_PROXY"):
        env.pop(k, None)
    return env

def count_orphans():
    """Count jg/javaw processes left after a run."""
    cnt = 0
    for pid in os.listdir("/proc") if os.path.isdir("/proc") else []:
        if not pid.isdigit():
            continue
        try:
            with open(f"/proc/{pid}/comm", "r") as f:
                comm = f.read().strip().lower()
            if comm in ("jg", "javaw", "java"):
                cnt += 1
        except (OSError, IOError):
            continue
    return cnt

def main():
    if len(sys.argv) < 4:
        sys.exit("usage: run_partition.py <name> <tcl> <part_dir> [wall_s] [per_prop_s]")
    name = sys.argv[1]
    tcl_path = sys.argv[2]
    part_dir = sys.argv[3]
    wall_s = int(sys.argv[4]) if len(sys.argv) > 4 else 1800
    # per_prop_s not used by this wrapper (set in tcl)

    proj_dir = os.path.join(part_dir, "fpv_proj_c31_rerun")
    if os.path.exists(proj_dir):
        shutil.rmtree(proj_dir, ignore_errors=True)
    os.makedirs(proj_dir, exist_ok=True)
    log_path = os.path.join(proj_dir, "jg.log")

    # argv to jg: -fpv -batch -no_wait -proj <dir> -tcl <tcl>
    argv = [PROXY_WRAPPER, JG_BINARY,
            "-fpv", "-batch", "-no_wait",
            "-proj", proj_dir,
            "-tcl", tcl_path]

    print(f"[run_partition] name={name} wall={wall_s}s proj={proj_dir}", flush=True)
    print(f"[run_partition] argv={' '.join(argv)}", flush=True)

    env = make_clean_env()
    start = time.time()
    # setsid creates a new process group so we can kill the whole tree
    proc = subprocess.Popen(argv, env=env, cwd=proj_dir,
                            stdout=open(log_path, "wb"),
                            stderr=subprocess.STDOUT,
                            start_new_session=True)
    pgid = os.getpgid(proc.pid)
    rc = None
    timed_out = False
    try:
        while True:
            try:
                rc = proc.wait(timeout=10)
                break
            except subprocess.TimeoutExpired:
                elapsed = time.time() - start
                if elapsed > wall_s:
                    print(f"[run_partition] WALL CLOCK EXCEEDED {wall_s}s — killing process group {pgid}", flush=True)
                    timed_out = True
                    try:
                        os.killpg(pgid, signal.SIGTERM)
                    except OSError:
                        pass
                    time.sleep(5)
                    try:
                        os.killpg(pgid, signal.SIGKILL)
                    except OSError:
                        pass
                    try:
                        rc = proc.wait(timeout=15)
                    except subprocess.TimeoutExpired:
                        rc = -999
                    break
    finally:
        try:
            os.killpg(pgid, signal.SIGKILL)
        except OSError:
            pass

    elapsed = time.time() - start
    orphans = count_orphans()
    print(f"[run_partition] name={name} rc={rc} elapsed={elapsed:.1f}s timed_out={timed_out} orphan_count={orphans}", flush=True)

    # Write a manifest
    manifest = {
        "partition": name,
        "rc": rc,
        "elapsed_s": round(elapsed, 2),
        "timed_out": timed_out,
        "orphan_count": orphans,
        "log_path": log_path,
        "proj_dir": proj_dir,
        "wall_s_budget": wall_s,
    }
    import json
    with open(os.path.join(part_dir, "run_manifest.json"), "w") as f:
        json.dump(manifest, f, indent=2)
    print(json.dumps(manifest, indent=2), flush=True)

if __name__ == "__main__":
    main()
