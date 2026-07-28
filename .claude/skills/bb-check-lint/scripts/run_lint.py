#!/home/s8/Babel/.venv/bin/python
"""run_lint.py — Phase 2: execute the rendered lint driver script.

Mirrors bb-invoke-genus/run_genus.py contract:
  source env → version-check (best-effort) → timeout → capture log → append exit:<rc>.

The driver script itself decides JasperGold-then-xrun. This wrapper runs it
under a timeout and normalizes the result into a JSON blob for parse_lint.py.
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_JG_VERSION = "2026.03"   # cadence_tool_versions.md
CANONICAL_XRUN_VERSION = "26.03"    # cadence_tool_versions.md
TIMEOUT_DEFAULT = 300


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


def _detect_engines(env_script: str) -> dict:
    """Best-effort version probe; never fatal."""
    probe = {"jaspergold": None, "xrun": None}
    env = source_prefix(env_script)
    v = sh(f"{env}command -v jaspergold >/dev/null 2>&1 && jaspergold -version 2>&1 | head -3")
    probe["jaspergold"] = v.strip() or None
    v2 = sh(f"{env}command -v xrun >/dev/null 2>&1 && xrun -version 2>&1 | head -3")
    probe["xrun"] = v2.strip() or None
    return probe


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--script", required=True, help="rendered lint .sh path")
    ap.add_argument("--log", required=True, help="summary log path")
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design-name", required=True)
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_CHECK_LINT",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    versions = _detect_engines(env_script)

    try:
        proc = subprocess.run(
            ["bash", args.script], text=True, capture_output=True, timeout=timeout_s
        )
        log_text = (proc.stdout or "") + (proc.stderr or "")
    except subprocess.TimeoutExpired:
        Path(args.log).parent.mkdir(parents=True, exist_ok=True)
        Path(args.log).write_text("LINT_TIMEOUT\n" + f"engine_versions={versions}\n"
                                  + "exit:124\n")
        print(json.dumps({
            "valid": False, "error": "LINT_TIMEOUT", "engine": None,
            "log_path": args.log, "stamp": args.stamp, "returncode": 124,
        }))
        return 0

    Path(args.log).parent.mkdir(parents=True, exist_ok=True)
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nengine_versions={json.dumps(versions)}\n")
        f.write(f"exit:{proc.returncode}\n")

    # The driver writes ENGINE_USED: into its own summary log (same file).
    engine = None
    for line in log_text.splitlines():
        if line.startswith("ENGINE_USED:"):
            engine = line.split(":", 1)[1].strip() or None
            break

    err = None
    if proc.returncode == 124:
        err = "LINT_TIMEOUT"
    elif "BOTH_ENGINES_FAILED" in log_text:
        err = "LINT_ENGINE_UNAVAILABLE"
    elif ("JASPERGOLD_ENGINE_FAILED" in log_text or "XRUN_ENGINE_FAILED" in log_text
          or "JASPERGOLD_SETUP_FAIL" in log_text):
        err = "LINT_ENGINE_SETUP_FAIL"

    result = {
        "valid": err is None,
        "error": err,
        "engine": engine,
        "design_name": args.design_name,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
