#!/home/s8/Babel/.venv/bin/python
"""run_genus.py — Phase 2: invoke Cadence Genus on the rendered TCL.

Pre: render_genus_tcl.py has written genus_<stamp>.tcl.
This mirrors the open-source run_yosys.py contract: source env → version-check → timeout →
capture log → append exit:<rc>.
"""
from __future__ import annotations
import argparse
import os
import shlex
import subprocess
import sys
import time
from pathlib import Path

_SCRIPTS = Path(__file__).resolve().parents[4] / ".claude" / "scripts"
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))
from run_manifest import write_manifest

CANONICAL_VERSION = "25.12"   # cadence_tool_versions.md
TIMEOUT_DEFAULT = 3600         # Genus is heavier than yosys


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
    ap.add_argument("--log", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design", default=None,
                    help="design slug; when set with --run-tag, writes runs manifest provenance")
    ap.add_argument("--run-tag", default=None, help="run tag for manifest provenance")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_GENUS",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # 1. version check
    ver = sh(f"{env}command -v genus >/dev/null 2>&1 && genus -no_gui -version 2>&1 | head -8")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected Genus {CANONICAL_VERSION}, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        import json; print(json.dumps(result))
        return 1

    # 2. run genus -files
    cmd = f"set -e; {env}timeout {timeout_s} genus -no_gui -files {shlex.quote(args.tcl)}"
    started_at = time.strftime("%Y-%m-%dT%H:%M:%S%z")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    ended_at = time.strftime("%Y-%m-%dT%H:%M:%S%z")
    log_text = (proc.stdout or "") + (proc.stderr or "")
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 3. error classification
    err = None
    low = log_text.lower()
    if "checking out license" in low and "license checkout complete" not in low:
        err = "LICENSE_CHECKOUT_FAILED"
    elif proc.returncode == 124 or "exit:124" in log_text:
        err = "GENUS_TIMEOUT"
    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: valid is finalized by parse_genus.py (netlist existence + cell_count>0).

    # 4. run manifest (real provenance; harness H7/P1.11). Opt-in via --design/--run-tag
    # so legacy callers are unaffected; best-effort (never fails the run).
    if args.design and args.run_tag:
        out_dir = Path(args.tcl).resolve().parent
        try:
            result["manifest_path"] = write_manifest(
                out_dir, design=args.design, stage="synth", run_tag=args.run_tag,
                status="pass" if result["valid"] else "fail",
                tool_name="genus", tool_version=CANONICAL_VERSION,
                command=cmd, started_at=started_at, ended_at=ended_at,
                exit_code=proc.returncode,
                inputs=[args.tcl], outputs=[str(out_dir / "netlist.v")],
            )
        except Exception as e:  # noqa: BLE001 — manifest is best-effort
            result["manifest_error"] = str(e)

    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
