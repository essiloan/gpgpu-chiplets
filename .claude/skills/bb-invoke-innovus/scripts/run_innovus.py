#!/home/s8/Babel/.venv/bin/python
"""run_innovus.py — Phase 2: invoke Cadence Innovus on the rendered TCL.

Pre: render_innovus_tcl.py has written innovus_<stamp>.tcl.
Same contract shape as run_genus.py: source env → version-check → timeout → capture log →
append exit:<rc>. PD is heavier than synthesis, so the default timeout is 2× Genus.
"""
from __future__ import annotations
import argparse
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_VERSION = "25.12"   # cadence_tool_versions.md → Innovus 25.12-s079_1
TIMEOUT_DEFAULT = 7200         # PD is heavier than synth (Genus default is 3600)


def sh(cmd: str, **kw) -> str:
    return subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True, **kw).stdout


HARNESS_ROOT = Path(__file__).resolve().parents[4]
DEFAULT_ENV_SCRIPT = HARNESS_ROOT / ".claude" / "scripts" / "cadence_env.sh"

# Stage-0 run-manifest integration (opt-in, best-effort — mirrors run_genus.py).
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
    ap.add_argument("--design", default=None, help="design slug (opt-in run-manifest)")
    ap.add_argument("--run-tag", default=None, help="run tag (opt-in run-manifest)")
    ap.add_argument("--stage", default="innovus", help="run-manifest stage label")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_INNOVUS",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # 1. version check
    ver = sh(f"{env}command -v innovus >/dev/null 2>&1 && innovus -version 2>&1 | head -5")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected Innovus {CANONICAL_VERSION}, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        import json; print(json.dumps(result))
        return 1

    # 2. run innovus -no_gui -files (headless, no DISPLAY)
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
    # A1 — Innovus Advanced-Node (ADN) license lapsed. Loading ASAP7 7nm tech LEF without the
    # Innovus_7nm_Opt (INVS07) option triggers IMPLIC-90 / IMPLF-253 and a segfault (exit 139).
    # This arm is a GUARD: it does NOT fire on this box today — INVS07 was added to the
    # entitlement on 2026-07-09 and `read_physical`/`loadLefFile` on ASAP7 now succeed with an
    # explicit `invs_7nm` checkout (verified). It exists so that if INVS07 lapses (all features
    # expire 31-jul-2026) PD fails closed here instead of silently mis-running. See
    # doc/cadence_harness/cadence_license_blocks.md (block A1, resolved).
    if "implic-90" in low or "implf-253" in low or proc.returncode == 139:
        err = "INNOVUS_ADN_LICENSE_BLOCKED"
    elif ("checking out license" in low and "license checkout complete" not in low) \
            or "no license" in low or "license error" in low:
        err = "LICENSE_CHECKOUT_FAILED"
    elif proc.returncode == 124 or "exit:124" in log_text:
        err = "INNOVUS_TIMEOUT"
    import json
    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: valid is finalized by parse_innovus.py (it checks .enc/.def/.gds existence).
    # Stage-0 run-manifest (opt-in): record provenance for designs/<d>/runs/<tag>_<stage>/.
    if args.design and args.run_tag and write_manifest is not None:
        try:
            run_dir = Path(args.tcl).resolve().parent
            write_manifest(run_dir, design=args.design, stage=args.stage, run_tag=args.run_tag,
                           status="pass" if result.get("valid") else "fail",
                           tool_name="innovus", tool_version=CANONICAL_VERSION,
                           tool_binary=sh("command -v innovus").strip() or None,
                           command=f"innovus -no_gui -files {args.tcl}",
                           exit_code=proc.returncode)
        except Exception as e:  # noqa: BLE001 — manifest is best-effort, never fails the run
            result["manifest_error"] = str(e)
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
