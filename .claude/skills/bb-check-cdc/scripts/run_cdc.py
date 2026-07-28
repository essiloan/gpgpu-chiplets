#!/home/s8/Babel/.venv/bin/python
"""run_cdc.py — Phase 2: invoke JasperGold CDC on the rendered TCL.

Contract mirrors bb-invoke-genus/run_genus.py:
  source env → version-check → license probe → timeout → capture log → exit:<rc>.
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "2026.03"   # cadence_tool_versions.md
TIMEOUT_DEFAULT = 600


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
    ap.add_argument("--file-list", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design-name", required=True)
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_CHECK_CDC",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # 1. source + version check
    ver = sh(f"{env}command -v jaspergold >/dev/null 2>&1 && jaspergold -version 2>&1 | head -5")

    err = None
    if not ver.strip():
        err = "JASPERGOLD_NOT_FOUND"
    elif CANONICAL_VERSION not in ver:
        # D3 fix: the old `CANONICAL_VERSION not in ver and "jaspergold" not in ver.lower()`
        # silently passed a WRONG-version JasperGold (the `and` clause made wrong-version +
        # binary-present evaluate False). Mirror run_genus/run_conformal: absent→NOT_FOUND,
        # present-but-wrong→VERSION_MISMATCH, both fail-closed.
        err = "VERSION_MISMATCH"
    if err is not None:
        Path(args.log).write_text(
            f"jaspergold version probe:\n{ver}\nexit:1\nerror:{err}\n"
        )
        print(json.dumps({"valid": False, "error": err, "log_path": args.log,
                          "stamp": args.stamp, "design_name": args.design_name}))
        return 0

    # 2. run jaspergold -cdc -batch -tcl tcl
    # ⚠️ The top-level `jaspergold` CLI has NO `-f` flag (→ ESW072 "Unrecognized switch").
    # RTL files are read inside the TCL via `analyze -sv`, so only `-tcl` is passed.
    # `-batch` runs headless (no GUI session server) — required for harness automation.
    cmd = (f"set -e; {env}"
           f"timeout {timeout_s} jaspergold -cdc -batch "
           f"-tcl {shlex.quote(args.tcl)}")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")

    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 3. error classification
    low = log_text.lower()
    if proc.returncode == 124:
        err = "CDC_TIMEOUT"
    elif "checking out license" in low and "license checkout complete" not in low:
        err = "CDC_LICENSE_FAILED"
    elif "license check failed" in low:  # the actual JG/Conformal license-fail string
        err = "CDC_LICENSE_FAILED"
    elif "elaborate" in low and ("error" in low or "failed" in low):
        err = "CDC_ELABORATE_FAIL"
    elif proc.returncode != 0:
        # A non-zero exit with no recognized pattern — still classified so the agent
        # gets a concrete error instead of error=None hiding the cause.
        err = "CDC_RUN_FAILED"

    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "tcl_path": args.tcl,
        "stamp": args.stamp,
        "design_name": args.design_name,
        "returncode": proc.returncode,
    }
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
