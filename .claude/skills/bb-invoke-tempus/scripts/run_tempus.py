#!/home/s8/Babel/.venv/bin/python
"""run_tempus.py — Phase 2: invoke the Cadence STA engine on the rendered TCL.

Pre: render_tempus_tcl.py has written tempus_<stamp>.tcl or innovus_timing_<stamp>.tcl.

Engine selection (default innovus — standalone tempus is NOT on this box):
  - engine=innovus : version-check `innovus -version` contains 25.12; run `innovus -no_gui -files`
  - engine=tempus  : version-check `tempus -version`; on this box the binary is absent →
                     emit ENGINE_NOT_FOUND so the caller can fall back to engine=innovus.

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

INNOVUS_VERSION = "25.12"   # cadence_tool_versions.md (Innovus 25.12-s079_1)
TIMEOUT_DEFAULT = 900       # STA is lighter than synth/PD


def sh(cmd: str, **kw) -> str:
    return subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True, **kw).stdout


HARNESS_ROOT = Path(__file__).resolve().parents[4]
DEFAULT_ENV_SCRIPT = HARNESS_ROOT / ".claude" / "scripts" / "cadence_env.sh"

# Stage-0 run-manifest integration (opt-in, best-effort).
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
    ap.add_argument("--engine", default="innovus", choices=["innovus", "tempus"])
    ap.add_argument("--design", default=None)
    ap.add_argument("--run-tag", default=None)
    ap.add_argument("--stage", default="timing")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_TEMPUS",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))
    Path(args.log).parent.mkdir(parents=True, exist_ok=True)

    # 1. resolve + version-check the engine
    binary = args.engine   # 'innovus' or 'tempus'
    presence = sh(f"{env}command -v {binary} >/dev/null 2>&1 && echo FOUND || echo MISSING")
    if "MISSING" in presence:
        # engine=tempus is EXPECTED to hit this on this box (no standalone tempus)
        result = {"valid": False, "error": "ENGINE_NOT_FOUND",
                  "detail": f"`{binary}` not on PATH (engine={args.engine}). "
                            f"Fall back to engine=innovus."}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    if args.engine == "tempus":
        ver = sh(f"{env}tempus -version 2>&1 | head -5")
        expected = None  # standalone tempus version is not pinned in cadence_tool_versions.md
    else:
        ver = sh(f"{env}innovus -version 2>&1 | head -5")
        expected = INNOVUS_VERSION

    if expected is not None and expected not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected {args.engine} {expected}, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 2. run the engine
    gui_flag = "" if args.engine == "tempus" else "-no_gui"
    cmd = (f"{env}"
           f"timeout {timeout_s} {binary} {gui_flag} -files {shlex.quote(args.tcl)}")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 4. error classification (finalized by parse_sta.py)
    err = None
    if proc.returncode == 124 or "exit:124" in log_text:
        err = "TEMPUS_TIMEOUT"
    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "engine": args.engine,
        "log_path": args.log,
        "tcl_path": args.tcl,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    if args.design and args.run_tag and write_manifest is not None:
        try:
            run_dir = Path(args.tcl).resolve().parent
            write_manifest(run_dir, design=args.design, stage=args.stage, run_tag=args.run_tag,
                           status="pass" if result.get("valid") else "fail",
                           tool_name=args.engine, command=f"{args.engine} -files {args.tcl}",
                           exit_code=proc.returncode)
        except Exception as e:  # noqa: BLE001
            result["manifest_error"] = str(e)
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
