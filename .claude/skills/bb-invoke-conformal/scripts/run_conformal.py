#!/home/s8/Babel/.venv/bin/python
"""run_conformal.py — Phase 2: invoke Cadence Conformal LEC on the rendered do-file.

Pre: render_conformal_do.py has written lec_<stamp>.do.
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

# cadence_tool_versions.md: Conformal LEC is exposed as `lec` 25.20-s200 on this box.
CANONICAL_VERSION = "25.20"
TIMEOUT_DEFAULT = 1800  # LEC is lighter than synthesis; most designs finish in minutes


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
    ap.add_argument("--dofile", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design", default=None)
    ap.add_argument("--run-tag", default=None)
    ap.add_argument("--stage", default="lec")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_INVOKE_CONFORMAL",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    # 1. version check — Conformal LEC is exposed as `lec`.
    ver = sh(f"{env}command -v lec >/dev/null 2>&1 && lec -version 2>&1 | head -5")
    if CANONICAL_VERSION not in ver:
        result = {"valid": False, "error": "VERSION_MISMATCH",
                  "detail": f"expected Conformal LEC {CANONICAL_VERSION}x via `lec`, got:\n{ver}"}
        Path(args.log).write_text(result["detail"])
        print(json.dumps(result))
        return 1

    # 2. run lec on the rendered do-file.
    # Flags are load-bearing on this box's AI-STUDIO `lec` 25.20-s200 build:
    #   -LPGXL   checks out the OWNED `Conformal_Low_Power_GXL` license. Without it `lec` demands
    #            the ABSENT `CFMA_Basic` feature and exits 127 (LMF-02005, "No such feature").
    #   -TCLmode the AI-STUDIO default interpreter rejects classic Conformal verbs (even `puts`
    #            → "Unknown command"); the renderer's do-file is Tcl-mode.
    #   -NOGui   headless.
    #   </dev/null  Tcl-mode `exit` prompts on closed stdin; EOF exits clean at rc=0.
    cmd = (f"{env}"
           f"timeout {timeout_s} lec -LPGXL -TCLmode -NOGui "
           f"-Dofile {shlex.quote(args.dofile)} </dev/null")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    # 4. error classification
    err = None
    low = log_text.lower()
    # Conformal's license-fail prints "// License check failed!" and exits 127 (distinct from a
    # clean run); earlier code looked only for "checking out license"/"no such feature", which
    # never matched this box's failure string → error stayed None, hiding a license outage.
    if ("checking out license" in low and "license checkout complete" not in low) \
       or "license request failed" in low or "no such feature" in low \
       or "license check failed" in low:
        err = "LICENSE_CHECKOUT_FAILED"
    elif proc.returncode == 127:
        # `lec` was found (version check above passed), so rc=127 here is its license-fail exit.
        err = "LICENSE_CHECKOUT_FAILED"
    elif proc.returncode == 124 or "exit:124" in log_text:
        err = "CONFORMAL_TIMEOUT"
    elif proc.returncode != 0:
        err = f"CONFORMAL_EXIT_{proc.returncode}"

    result = {
        "valid": err is None and proc.returncode == 0,
        "error": err,
        "log_path": args.log,
        "stamp": args.stamp,
        "returncode": proc.returncode,
    }
    # NOTE: valid/match is finalized by parse_conformal.py (it inspects the report).
    if args.design and args.run_tag and write_manifest is not None:
        try:
            run_dir = Path(args.dofile).resolve().parent
            write_manifest(run_dir, design=args.design, stage=args.stage, run_tag=args.run_tag,
                           status="pass" if result.get("valid") else "fail",
                           tool_name="lec", tool_version=CANONICAL_VERSION,
                           command=f"lec -LPGXL -TCLmode -NOGui -Dofile {args.dofile}",
                           exit_code=proc.returncode)
        except Exception as e:  # noqa: BLE001
            result["manifest_error"] = str(e)
    print(json.dumps(result))
    return 0 if result.get("valid") else 1


if __name__ == "__main__":
    sys.exit(main())
