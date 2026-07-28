#!/home/s8/Babel/.venv/bin/python
"""run_jaspergold.py — Phase 2: invoke Cadence JasperGold on the rendered TCL.

Pre: render_jaspergold_tcl.py has written jg_<stamp>.tcl.
Mirrors run_genus.py: source env → version-check → timeout → capture log → append exit:<rc>.
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "2026.03"   # cadence_tool_versions.md: JasperGold 2026.03 FCS
TIMEOUT_DEFAULT = 3600          # formal proof can be long


def sh(cmd: str, **kw) -> str:
    return subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True, **kw).stdout


HARNESS_ROOT = Path(__file__).resolve().parents[4]
DEFAULT_ENV_SCRIPT = HARNESS_ROOT / ".claude" / "scripts" / "cadence_env.sh"


def source_prefix(env_script: str) -> str:
    p = Path(env_script)
    if not p.is_absolute():
        p = HARNESS_ROOT / p
    if p.is_file():
        return f"source {shlex.quote(str(p))} >/dev/null 2>&1; "
    return ""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tcl", required=True)
    ap.add_argument("--file-list", required=True,
                    help="passed to jaspergold -f (design read inside TCL too)")
    ap.add_argument("--log", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--worker-threads", type=int, default=None)
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_JASPERGOLD",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # Resolve worker threads (default: nproc)
    if args.worker_threads:
        wt = args.worker_threads
    else:
        nproc = sh("nproc 2>/dev/null || echo 4").strip()
        try:
            wt = max(1, int(nproc))
        except ValueError:
            wt = 4

    # 1. version check — JasperGold prints "2026.03 FCS 64 bits" on this host.
    ver = sh(f"{env}command -v jaspergold >/dev/null 2>&1 && jaspergold -version 2>&1 | head -5")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected JasperGold {CANONICAL_VERSION}, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 2. run jaspergold -worker_thread N -f file_list -tcl <tcl>
    #    The TCL does the authoritative read_file -f; -f here forwards the same list.
    cmd = (f"set -e; {env}"
           f"timeout {timeout_s} jaspergold -worker_thread {wt} "
           f"-f {shlex.quote(args.file_list)} -tcl {shlex.quote(args.tcl)}")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 4. error classification
    err = None
    low = log_text.lower()
    if ("checking out license" in low and "license checkout complete" not in low) \
       or "license request failed" in low or "no such feature" in low:
        err = "LICENSE_CHECKOUT_FAILED"
    elif proc.returncode == 124 or "exit:124" in log_text:
        err = "JG_TIMEOUT"

    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: detailed proven/falsified/unknown is finalized by parse_jaspergold.py.
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
