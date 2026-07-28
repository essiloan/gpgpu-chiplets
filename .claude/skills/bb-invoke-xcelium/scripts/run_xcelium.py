#!/home/s8/Babel/.venv/bin/python
"""run_xcelium.py — Phase 2: invoke the rendered Xcelium bash script.

Pre: render_xcelium_sh.py has written run_xcelium_<stamp>.sh.
Mirrors run_genus.py contract: source env → version-check → timeout → capture log →
append exit:<rc>. The xrun process itself writes its own log via `-l`; we additionally
capture stdout/stderr so parse_sim_log.py sees the full transcript.
"""
from __future__ import annotations
import argparse
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "26.03"   # cadence_tool_versions.md (xrun 26.03-a081)
TIMEOUT_DEFAULT = 1800         # xrun RTL sim is lighter than genus synth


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
    ap.add_argument("--script", required=True, help="rendered run_xcelium_<stamp>.sh")
    ap.add_argument("--log", required=True, help="xrun_<stamp>.log capture path")
    ap.add_argument("--stamp", required=True)
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_XCELIUM",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    Path(args.log).parent.mkdir(parents=True, exist_ok=True)

    # 1. version check
    ver = sh(f"{env}command -v xrun >/dev/null 2>&1 && xrun -version 2>&1 | head -8")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected xrun {CANONICAL_VERSION}, got:\n{ver}"}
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

    # 4. error classification (finalized by parse_sim_log.py)
    err = None
    low = log_text.lower()
    if proc.returncode == 124 or "exit:124" in log_text:
        err = "XCELIUM_TIMEOUT"
    elif "license" in low and ("denied" in low or "checkout" in low and "complete" not in low):
        err = "LICENSE"
    elif re.search(r"\bBDOPT\b|Unknown option", log_text):
        # An invalid xrun flag (e.g. a VCS/Verdi-style flag the renderer emitted by mistake).
        # Without this, the run aborts at option-parse and `error` stays None, hiding the cause.
        err = "XCELIUM_BAD_OPTION"
    elif proc.returncode != 0:
        err = f"XCELIUM_EXIT_{proc.returncode}"
    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "script_path": args.script,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: valid is finalized by parse_sim_log.py (it checks assertions_pass / sim exit).
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
