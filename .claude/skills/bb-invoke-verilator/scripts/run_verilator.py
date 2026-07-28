#!/home/s8/Babel/.venv/bin/python
"""run_verilator.py — Phase 2: invoke the rendered Verilator build+sim script.

Pre: render_verilator_sh.py has written run_verilator_<stamp>.sh.
Mirrors run_xcelium.py: source env → version-check → timeout → capture log → append exit:<rc>.
Verilator is OSS/license-free, so there is no LICENSE error class (kept None).
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "5.050"   # cadence_tool_versions.md / native s8 binary
TIMEOUT_DEFAULT = 1800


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
    ap.add_argument("--script", required=True, help="rendered run_verilator_<stamp>.sh")
    ap.add_argument("--log", required=True, help="verilator_<stamp>.log capture path")
    ap.add_argument("--stamp", required=True)
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_VERILATOR",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    Path(args.log).parent.mkdir(parents=True, exist_ok=True)

    # 1. version check
    ver = sh(f"{env}command -v verilator >/dev/null 2>&1 && verilator --version 2>&1 | head -3")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected verilator {CANONICAL_VERSION}, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 2. run the rendered script under timeout
    cmd = f"{env}timeout {timeout_s} bash {shlex.quote(args.script)}"
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 3. error classification (finalized by parse_verilator.py)
    err = None
    if proc.returncode == 124 or "exit:124" in log_text:
        err = "VERILATOR_TIMEOUT"
    elif "VERILATOR_BUILD_FAILED" in log_text:
        err = "VERILATOR_BUILD_FAILED"
    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "script_path": args.script,
        "stamp": args.stamp,
        "engine": "verilator",
        "returncode": proc.returncode,
    }
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
