#!/home/s8/Babel/.venv/bin/python
"""run_cov.py — Phase 2: invoke IMC on the rendered coverage-report TCL.

Contract mirrors bb-invoke-genus/run_genus.py:
  source env → version-check → license probe → timeout → capture log → exit:<rc>.

The upstream `bb-invoke-xcelium` must have compiled with `-coverage all`; this
driver only reads the resulting cov_work/ directory.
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

CANONICAL_VERSION = "26.03"   # If IMC is installed, it should match the Xcelium family.
TIMEOUT_DEFAULT = 300

# The ONE coverage metric obtainable without IMC: functional % the TB prints via $display.
# (Probed 2026-07-09: xcelium 26.03 has no TCL text coverage-report path; see imc_free_coverage
# situation report. Structural line/branch/toggle stay fail-closed until IMC is available.)
_SIM_COV_RE = re.compile(r"Coverage:\s*(\d+(?:\.\d+)?)\s*%", re.IGNORECASE)


def _functional_from_simlog(sim_log: str):
    if not sim_log or not Path(sim_log).is_file():
        return None
    sims = [float(m.group(1)) for m in _SIM_COV_RE.finditer(Path(sim_log).read_text(errors="replace"))]
    return round(max(sims), 2) if sims else None


def _emit_absent(args, err: str) -> None:
    """IMC/cov_work unavailable → fail-closed, but DO surface the one honest metric we can get
    (functional % from the simlog) so it isn't silently lost. Structural coverage stays null."""
    func = _functional_from_simlog(args.sim_log)
    result = {
        "valid": False, "error": err, "log_path": args.log,
        "stamp": args.stamp, "design_name": args.design_name,
        "coverage_engine": "simlog-functional-only (IMC absent)" if func is not None else None,
        "functional_coverage": func,   # the only measurable metric without IMC; may be None
        "code_coverage": None,         # line/branch/toggle NOT measured — never fabricated
    }
    if args.coverage_json:
        Path(args.coverage_json).parent.mkdir(parents=True, exist_ok=True)
        Path(args.coverage_json).write_text(json.dumps(result, indent=2))
    print(json.dumps(result))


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
    ap.add_argument("--cov-work", required=True)
    ap.add_argument("--tcl", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--sim-log", default=None,
                    help="sim log path; when IMC is absent, functional % is surfaced from here")
    ap.add_argument("--coverage-json", default=None,
                    help="optional: on IMC-absent, write a simlog-functional-only report here")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    env = source_prefix(env_script)
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_COLLECT_COVERAGE",
                                   os.environ.get("BB_CAD_TIMEOUT_DEFAULT", TIMEOUT_DEFAULT)))

    err = None
    if not Path(args.cov_work).is_dir():
        err = "COV_WORK_MISSING"
        Path(args.log).write_text(f"cov_work not found: {args.cov_work}\nexit:2\nerror:{err}\n")
        _emit_absent(args, err)
        return 0

    ver = sh(f"{env}command -v imc >/dev/null 2>&1 && imc -version 2>&1 | head -5")
    if CANONICAL_VERSION not in ver and "imc" not in ver.lower():
        err = "IMC_NOT_FOUND" if not ver.strip() else "VERSION_MISMATCH"
        Path(args.log).write_text(f"imc version probe:\n{ver}\nexit:1\nerror:{err}\n")
        _emit_absent(args, err)
        return 0

    cmd = (f"set -e; {env}"
           f"timeout {timeout_s} imc -covdir {shlex.quote(args.cov_work)} -exec {shlex.quote(args.tcl)}")
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log_text = (proc.stdout or "") + (proc.stderr or "")

    Path(args.log).parent.mkdir(parents=True, exist_ok=True)
    with open(args.log, "w") as f:
        f.write(log_text)
        f.write(f"\nexit:{proc.returncode}\n")

    low = log_text.lower()
    if proc.returncode == 124:
        err = "IMC_TIMEOUT"
    elif "checking out license" in low and "license checkout complete" not in low:
        err = "IMC_LICENSE_FAILED"
    elif proc.returncode != 0:
        err = "IMC_RUN_FAILED"

    result = {
        "valid": err is None,
        "error": err,
        "log_path": args.log,
        "tcl_path": args.tcl,
        "cov_work": args.cov_work,
        "stamp": args.stamp,
        "design_name": args.design_name,
        "returncode": proc.returncode,
    }
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
