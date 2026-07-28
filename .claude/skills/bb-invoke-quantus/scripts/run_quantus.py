#!/home/s8/Babel/.venv/bin/python
"""run_quantus.py — Phase 2: invoke QRC/extractRC through Innovus on the rendered TCL.

Pre: render_quantus_tcl.py has written quantus_<stamp>.tcl.

Reality: `quantus` is NOT on PATH; QRC runs through `innovus -no_gui -files`.
Version-check pins Innovus 25.12. Standalone Quantus is an upgrade path only after a fresh
server capability probe.
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "25.12"   # Innovus 25.12 — QRC/extractRC execution path
TIMEOUT_DEFAULT = 1800


def sh(cmd: str, **kw) -> str:
    return subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True, **kw).stdout


HARNESS_ROOT = Path(__file__).resolve().parents[4]
DEFAULT_ENV_SCRIPT = HARNESS_ROOT / ".claude" / "scripts" / "cadence_env.sh"

sys.path.insert(0, str(HARNESS_ROOT / ".claude" / "scripts"))
try:
    from run_manifest import write_manifest  # type: ignore
except Exception:  # noqa: BLE001
    write_manifest = None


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
    ap.add_argument("--log", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--qrc-tech-file", default=os.environ.get("BB_ASAP7_QRC_TECH_FILE"))
    ap.add_argument("--design", default=None)
    ap.add_argument("--run-tag", default=None)
    ap.add_argument("--stage", default="extraction")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_QUANTUS",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # 0. fast-fail: missing qrc tech file
    if not Path(args.qrc_tech_file).is_file():
        result = {"valid": False, "error": "QRC_TECH_FILE_MISSING",
                  "detail": f"qrc_tech_file not found: {args.qrc_tech_file}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 1. version check
    ver = sh(f"{env}command -v innovus >/dev/null 2>&1 && innovus -version 2>&1 | head -5")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected Innovus {CANONICAL_VERSION} QRC/extractRC path, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 2. run via innovus -no_gui -files
    cmd = (f"set -e; {env}"
           f"timeout {timeout_s} innovus -no_gui -files {shlex.quote(args.tcl)}")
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
        err = "QUANTUS_TIMEOUT"

    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: spef_path / rc_summary finalized by parse_quantus.py.
    if args.design and args.run_tag and write_manifest is not None:
        try:
            run_dir = Path(args.tcl).resolve().parent
            write_manifest(run_dir, design=args.design, stage=args.stage, run_tag=args.run_tag,
                           status="pass" if result.get("valid") else "fail",
                           tool_name="innovus_extractRC", tool_version=CANONICAL_VERSION,
                           command=f"innovus -no_gui -files {args.tcl}", exit_code=proc.returncode)
        except Exception as e:  # noqa: BLE001
            result["manifest_error"] = str(e)
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
