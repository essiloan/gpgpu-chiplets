#!/home/s8/Babel/.venv/bin/python
"""run_physverify.py — Phase 2: run physical verification via Innovus (or refuse external deck).

Reality (cadence_tool_versions.md): standalone Pegasus / Calibre are NOT installed. For
deck=innovus (default) we run `innovus -no_gui -files <tcl>` driving verify_drc /
verifyConnectivity / verifyGeometry. For deck=pegasus|calibre we probe for the binary and, if
absent, return DECK_BINARY_NOT_INSTALLED without consuming a license.
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "25.12"   # Innovus 25.12 — carries the verify_* commands
TIMEOUT_DEFAULT = 1800

# Map deck → command-line binary name to probe.
DECK_BINARY = {
    "innovus": "innovus",     # always present on this box
    "pegasus": "pegasus",
    "calibre": "calibre",
}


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
    ap.add_argument("--deck", required=True, choices=["innovus", "pegasus", "calibre"])
    ap.add_argument("--design", default=None)
    ap.add_argument("--run-tag", default=None)
    ap.add_argument("--stage", default="physverify")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_PHYSVERIFY",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # 1. deck binary probe — refuse external decks that aren't installed
    if args.deck != "innovus":
        binary = DECK_BINARY[args.deck]
        present = sh(f"{env}command -v {binary} >/dev/null 2>&1 && echo yes || echo no").strip()
        if present != "yes":
            result = {
                "valid": False,
                "error": "DECK_BINARY_NOT_INSTALLED",
                "detail": (f"--deck {args.deck} requested but binary '{binary}' is not on PATH. "
                           f"This box has no standalone Pegasus/Calibre. Re-run with --deck innovus "
                           f"(default) for Innovus built-in verify_drc/verifyConnectivity, or "
                           f"escalate to user to install a {args.deck} license."),
                "deck": args.deck,
                "stamp": args.stamp,
            }
            Path(args.log).write_text(result["detail"])
            print(json.dumps(result))
            return 1

    # 2. version check on Innovus (the only engine we actually run on this box)
    ver = sh(f"{env}command -v innovus >/dev/null 2>&1 && innovus -version 2>&1 | head -5")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected Innovus {CANONICAL_VERSION}, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 3. run via innovus -no_gui -files
    cmd = (f"set -e; {env}"
           f"timeout {timeout_s} innovus -no_gui -files {shlex.quote(args.tcl)}")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 5. error classification
    err = None
    low = log_text.lower()
    if ("checking out license" in low and "license checkout complete" not in low) \
       or "license request failed" in low or "no such feature" in low:
        err = "LICENSE_CHECKOUT_FAILED"
    elif proc.returncode == 124 or "exit:124" in log_text:
        err = "PHYSVERIFY_TIMEOUT"

    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "deck": args.deck,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: drc_violations / connectivity_ok / geometry_ok / clean finalized by parse_physverify.py.
    if args.design and args.run_tag and write_manifest is not None:
        try:
            run_dir = Path(args.tcl).resolve().parent
            write_manifest(run_dir, design=args.design, stage=args.stage, run_tag=args.run_tag,
                           status="pass" if result.get("valid") else "fail",
                           tool_name=f"innovus_verify_{args.deck}", tool_version=CANONICAL_VERSION,
                           command=f"innovus -no_gui -files {args.tcl}", exit_code=proc.returncode)
        except Exception as e:  # noqa: BLE001
            result["manifest_error"] = str(e)
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
