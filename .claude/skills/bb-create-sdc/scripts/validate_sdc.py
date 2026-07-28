#!/home/s8/Babel/.venv/bin/python
"""validate_sdc.py — Phase 3: SDC syntax validation via Cadence Genus or Tempus.

Replaces the open-source `sta -exit "read_sdc ...; exit"` (OpenSTA) check.
Both Genus and Tempus emit `Error:` / `Warning:` lines on stdout in the same
shape, so parse_sdc.py greps both. Engine selection:

  --validator auto   prefer Genus; choose Tempus only if Genus is unavailable and Tempus exists
  --validator genus  Genus read_sdc lint (primary, same engine as synthesis)
  --validator tempus Tempus sign-off STA (standalone upgrade path; not on Chiplet_Server PATH)

Strategy: render a tiny validation TCL that reads a dummy liberty + the SDC,
then `report_timing` / `check_sdc` to surface parse errors. By default it avoids
loading the full ASAP7 Liberty set so syntax checks stay fast. We do NOT need a
real netlist — Genus/Tempus accept `read_sdc` against an empty link to lint the
constraint syntax (a port-less link is fine; create_clock -name without -port is
virtual and parses cleanly).
"""
from __future__ import annotations
import argparse
import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

CANONICAL_GENUS_VERSION = "25.12"
CANONICAL_TEMPUS_VERSION = "25.12"

GENUS_TCL_TEMPLATE = """# validate_sdc_<stamp>.tcl — Genus SDC lint
set_db lib_search_path [list {lib_search_path}]
{read_lib_block}
# Build a tiny current design so read_sdc cannot stop in an interactive prompt
# with "Design not exist". User constraints may still fail normally.
if {{[catch {{
  read_hdl -sv {{ {dummy_hdl} }}
  elaborate __bb_sdc_dummy
}} bb_design_err]}} {{
  puts stderr "BB_SDC_DUMMY_DESIGN_ERROR: $bb_design_err"
  exit 1
}}
if {{[catch {{read_sdc {sdc_path}}} bb_sdc_err]}} {{
  puts stderr "BB_SDC_READ_ERROR: $bb_sdc_err"
  exit 1
}}
catch {{report_timing -lint}} bb_sdc_lint
exit
"""

TEMPUS_TCL_TEMPLATE = """# validate_sdc_<stamp>.tcl — Tempus SDC lint
set_path_collection_alert_option -severity warning
{read_lib_block}
read_sdc {sdc_path}
check_sdc
report_timing -lint
exit
"""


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


def _have(tool: str, env_script: str) -> str:
    """Return version string if tool is on PATH (after sourcing env), else ''."""
    env = source_prefix(env_script)
    version_cmd = f"{tool} -version"
    if tool == "genus":
        version_cmd = "genus -no_gui -version"
    return sh(f"{env}"
              f"command -v {tool} >/dev/null 2>&1 && {version_cmd} 2>&1 | head -8").strip()


def _render_genus_tcl(sdc_path: str, lib_glob: str, out_dir: Path, stamp: str) -> Path:
    import glob as _glob
    libs = sorted(_glob.glob(lib_glob)) if lib_glob else []
    if not libs:
        read_lib_block = "# (no liberty matched — dummy elaborate will fail fast)"
        lib_search_path = "."
    else:
        libs = libs[:1]
        read_lib_block = "read_lib {\n" + "\n".join(f"  {l}" for l in libs) + "\n}"
        lib_search_path = str(Path(libs[0]).parent)
    dummy_hdl = out_dir / f"sdc_dummy_{stamp}.sv"
    dummy_hdl.write_text("module __bb_sdc_dummy(input logic clk); endmodule\n")
    tcl = GENUS_TCL_TEMPLATE.format(
        lib_search_path=lib_search_path, read_lib_block=read_lib_block,
        dummy_hdl=str(dummy_hdl), sdc_path=sdc_path, stamp=stamp,
    )
    out = out_dir / f"validate_sdc_genus_{stamp}.tcl"
    out.write_text(tcl)
    return out

def _render_tempus_tcl(sdc_path: str, lib_glob: str, out_dir: Path, stamp: str) -> Path:
    import glob as _glob
    libs = sorted(_glob.glob(lib_glob))
    read_lib_block = ("read_lib {\n" + "\n".join(f"  {l}" for l in libs) + "\n}"
                      if libs else "# (no liberty — read_sdc still lints syntax)")
    tcl = TEMPUS_TCL_TEMPLATE.format(
        read_lib_block=read_lib_block, sdc_path=sdc_path, stamp=stamp,
    )
    out = out_dir / f"validate_sdc_tempus_{stamp}.tcl"
    out.write_text(tcl)
    return out


def _run(engine: str, tcl: Path, log: Path, timeout_s: int, env_script: str) -> int:
    env = source_prefix(env_script)
    if engine == "genus":
        cmd = f"set -e; {env}timeout {timeout_s} genus -no_gui -files {shlex.quote(str(tcl))}"
    else:  # tempus
        cmd = f"set -e; {env}timeout {timeout_s} tempus -files {shlex.quote(str(tcl))}"
    proc = subprocess.run(["bash", "-lc", cmd], text=True, capture_output=True)
    log.write_text((proc.stdout or "") + (proc.stderr or "") + f"\nexit:{proc.returncode}\n")
    return proc.returncode


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sdc", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--validator", default="auto", choices=["auto", "genus", "tempus"])
    sc7 = os.environ.get("SC7P5T_28", f"{os.environ.get('ASAP7_ROOT','')}/asap7sc7p5t_28")
    ap.add_argument("--lib-glob", default=os.environ.get(
        "BB_SDC_VALIDATE_LIB_GLOB",
        os.environ.get("BB_GENUS_LIB_GLOB", f"{sc7}/LIB/NLDM/*TT*.lib")),
        help="Liberty glob for dummy design elaborate; validator reads only the first match for speed")
    args = ap.parse_args()

    env_script = os.environ.get("BB_CAD_ENV", str(DEFAULT_ENV_SCRIPT))
    timeout_s = int(os.environ.get("BB_CAD_TIMEOUT_BB_CREATE_SDC", "180"))
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    genus_ver = _have("genus", env_script)
    tempus_ver = _have("tempus", env_script)

    chosen = None
    if args.validator == "genus" and genus_ver:
        chosen = "genus"
    elif args.validator == "tempus" and tempus_ver:
        chosen = "tempus"
    elif args.validator == "auto":
        if genus_ver:
            chosen = "genus"
        elif tempus_ver:
            chosen = "tempus"

    if chosen is None:
        log = out_dir / f"validate_sdc_{args.stamp}.log"
        log.write_text(f"genus_present={'yes' if genus_ver else 'no'}\n"
                       f"tempus_present={'yes' if tempus_ver else 'no'}\n"
                       f"exit:2\nerror:SDC_VALIDATOR_UNAVAILABLE\n")
        print(json.dumps({
            "valid": False, "error": "SDC_VALIDATOR_UNAVAILABLE",
            "validator": None, "log_path": str(log), "stamp": args.stamp,
        }))
        return 0

    if chosen == "genus":
        tcl = _render_genus_tcl(args.sdc, args.lib_glob, out_dir, args.stamp)
    else:
        tcl = _render_tempus_tcl(args.sdc, args.lib_glob, out_dir, args.stamp)

    log = out_dir / f"validate_sdc_{args.stamp}.log"
    rc = _run(chosen, tcl, log, timeout_s, env_script)

    print(json.dumps({
        "valid": rc == 0,
        "error": None if rc == 0 else ("SDC_VALIDATOR_TIMEOUT" if rc == 124 else "SDC_VALIDATOR_FAILED"),
        "validator": chosen,
        "log_path": str(log),
        "tcl_path": str(tcl),
        "stamp": args.stamp,
        "returncode": rc,
    }))
    return 0


if __name__ == "__main__":
    sys.exit(main())
