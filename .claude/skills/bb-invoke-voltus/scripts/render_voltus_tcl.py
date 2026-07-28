#!/home/s8/Babel/.venv/bin/python
"""render_voltus_tcl.py — Phase 1: render Innovus rail-analysis TCL.

Pure string formatting — no tool invocation. Emits voltus_<stamp>.tcl.

Reality on Chiplet_Server (see cadence_tool_versions.md): standalone `voltus` is NOT on PATH.
Innovus 25.12 exposes rail-analysis commands (`set_rail_analysis_mode`,
`set_rail_analysis_domain`, `analyze_rail`, `report_power_rail_results`). The renderer emits that
verified Innovus command set and the runner invokes it through the Innovus wrapper.
"""
from __future__ import annotations
import argparse
import os
import sys
from pathlib import Path

_SCRIPTS = Path(__file__).resolve().parents[4] / ".claude" / "scripts"
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))
from cadence_tcl_helpers import restore_design

TCL_TEMPLATE = r"""# -- voltus_{stamp}.tcl - Innovus rail-analysis power/IR evidence (cadence_harness)
# Auto-rendered. Do not hand-edit; re-run render_voltus_tcl.py.
# NOTE: Chiplet_Server does not expose standalone `voltus`; this Tcl uses the
# Innovus 25.12 rail-analysis command signatures probed on 2026-07-07.
# mode = {mode}, corner = {corner}, VDD = {vdd}V, rail_domain = {rail_domain}

# -- 1. Restore the routed Innovus design (.enc)
{restore_line}

# -- 2. Liberty (timing/power) + SPEF (parasitics)
read_lib {{
{lib_block}
}}

read_spef {spef}

# -- 3. Activity (dynamic mode only)
{activity_block}

# -- 4. Power and rail-analysis setup
set_power_analysis_mode -reset

set_rail_analysis_domain -name {rail_domain} -pwrnets {{{power_net}}} -gndnets {{{ground_net}}}
set_power_rail_layers_nets -enable_nets {{{power_net} {ground_net}}}

set_rail_analysis_mode -reset
set_rail_analysis_mode \
    -method {rail_method} \
    -accuracy {accuracy} \
    -avg_em_analysis true \
    -rms_em_analysis true \
    -peak_em_analysis true \
    -report_voltage_drop true \
    -em_report_line_threshold 1 \
    -em_threshold 0

# Auto-fetch voltage sources for the power net when pads/sources exist in the design database.
# The command signature was verified by `help create_power_pads`; there is no `-auto` option.
catch {{create_power_pads -net {{{power_net}}} -auto_fetch}} _bb_power_pad_status
puts "BB_POWER_PAD_STATUS $_bb_power_pad_status"

analyze_rail {rail_target} -type {rail_target_type} -output {out_dir}/rail_{stamp}

# -- 5. Power, IR and current-density evidence files
report_power > {out_dir}/power_{stamp}.rpt
report_power_rail_results -plot ir    -filename {out_dir}/rail_ir_{stamp}.rpt
report_power_rail_results -plot jpeak -filename {out_dir}/rail_jpeak_{stamp}.rpt
report_power_rail_results -plot jrms  -filename {out_dir}/rail_jrms_{stamp}.rpt

# Headline summary (what parse_voltus.py reads first)
report_power > {out_dir}/power_{stamp}.txt

# -- 6. Done
exit
"""


def expand_libs(pattern: str) -> list[str]:
    import glob
    return sorted(glob.glob(pattern))


def detect_activity_format(path: str) -> str:
    ext = Path(path).suffix.lower()
    if ext in (".fsdb",):
        return "FSDB"
    return "VCD"  # .vcd / .vcd.gz


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--innovus-enc", required=True,
                    help="path to <name>.enc dir saved by Innovus saveDesign")
    ap.add_argument("--spef", required=True)
    ap.add_argument("--liberty-glob", default=os.environ.get("BB_GENUS_LIB_GLOB",
                                                         f"{os.environ.get('SC7P5T_28','')}/LIB/NLDM/*TT*.lib"))
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--mode", required=True, choices=["static", "dynamic"])
    ap.add_argument("--activity-file", default=None)
    ap.add_argument("--corner", default="tt_0p77v_25c")
    ap.add_argument("--vdd", type=float, default=0.7)
    ap.add_argument("--power-net", default="VDD")
    ap.add_argument("--ground-net", default="VSS")
    ap.add_argument("--rail-domain", default="core_power")
    ap.add_argument("--rail-target-type", default="domain", choices=["domain", "net"])
    ap.add_argument("--accuracy", default="xd", choices=["xd", "hd"])
    args = ap.parse_args()

    if args.mode == "dynamic" and not args.activity_file:
        raise SystemExit("mode=dynamic requires --activity-file (VCD/FSDB)")

    libs = expand_libs(args.liberty_glob)
    if not libs:
        raise SystemExit(f"no liberty matched {args.liberty_glob}")

    lib_block = "\n".join(f"  {l}" for l in libs)

    # The .enc is a directory; restoreDesign wants <cell> <view> <enc_path>.
    # By convention the cell name = top_module, view = "route" (saveDesign after routing).
    enc_path = args.innovus_enc.rstrip("/")
    restore_line = restore_design(cell=args.top_module, view="route", enc=enc_path)

    if args.mode == "dynamic":
        afmt = detect_activity_format(args.activity_file)
        activity_block = f"read_activity_file {{{args.activity_file}}} -format {afmt} -set_net_freq true"
        rail_method = "dynamic"
    else:
        activity_block = "# (static mode — no activity file)"
        rail_method = "static"

    rail_target = args.rail_domain if args.rail_target_type == "domain" else args.power_net

    tcl = TCL_TEMPLATE.format(
        stamp=args.stamp, mode=args.mode, corner=args.corner, vdd=args.vdd,
        restore_line=restore_line,
        lib_block=lib_block, spef=args.spef,
        activity_block=activity_block,
        rail_method=rail_method, accuracy=args.accuracy,
        power_net=args.power_net, ground_net=args.ground_net,
        rail_domain=args.rail_domain,
        rail_target=rail_target, rail_target_type=args.rail_target_type,
        out_dir=args.out_dir,
    )
    out = Path(args.out_dir) / f"voltus_{args.stamp}.tcl"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
