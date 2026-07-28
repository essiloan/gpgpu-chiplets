#!/home/s8/Babel/.venv/bin/python
"""render_tempus_tcl.py — Phase 1: render the Cadence STA TCL.

Pure string formatting — no tool invocation. Two engines × two modes:

  engine=innovus (DEFAULT — the only path that runs on this box, no standalone tempus):
    mode=post_pd : restoreDesign <enc>  -> extractRC (Quantus) -> timeDesign + timeDesign -hold
                   -> per-corner report_timing (markers) -> setup_<corner>.rpt / hold_<corner>.rpt
    mode=synth   : init_design from netlist + LEF + lib + SDC (single corner) -> timeDesign

  engine=tempus (documented upgrade path — renders but run_tempus.py will hit ENGINE_NOT_FOUND
  on this box; the caller falls back to engine=innovus):
    mode=synth/post_pd : read_mmmc mmmc.tcl; read_netlist; init_design;
                         per-corner report_timing -delay_type max/min

Both engines emit `puts "=== CORNER <name> ==="` markers so parse_sta.py can segment the log
uniformly (mirrors the old open-source STA contract).

The MMMC recipe (create_corner / update_corner) is embedded from
references/asap7_cadence_corners.md for the tempus engine (mmmc.tcl).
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

# Corner → (qrc variant, liberty glob suffix) for the MMMC recipe.
CORNER_RC = {
    "ss_0p72v_100c": ("BB_ASAP7_QRC_SS", "*SS*.lib"),
    "tt_0p77v_25c":  ("BB_ASAP7_QRC_TT", "*TT*.lib"),
    "ff_0p88v_m40c": ("BB_ASAP7_QRC_FF", "*FF*.lib"),
}

SIGNOFF_CORNERS = ["ss_0p72v_100c", "tt_0p77v_25c", "ff_0p88v_m40c"]
SYNTH_CORNERS = ["tt_0p77v_25c"]


# ── engine=innovus ──────────────────────────────────────────────────────────────

INNOVUS_POSTPD_TEMPLATE = r"""# ── innovus_timing_<stamp>.tcl — Innovus integrated STA, post-PD (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_tempus_tcl.py.
# Sign-off STA on this box runs through Innovus integrated timing (no standalone tempus).

# 1. Load the saved Innovus design (MMMC views already defined at init_design in bb-invoke-innovus)
{restore_line}

# 2. Re-extract RC (Quantus, via extractRC) for sign-off-grade parasitics
extractRC

# 3. Optional external SPEF back-annotation (Quantus sign-off SPEF overrides extracted RC)
{spef_block}

# 4. Setup + hold across all MMMC views
puts "=== ANALYSIS setup ==="
timeDesign -prefix setup_{stamp} -outdir {out_dir}/timing_reports

puts "=== ANALYSIS hold ==="
timeDesign -hold -prefix hold_{stamp} -outdir {out_dir}/timing_reports

# 5. Per-corner report_timing with markers (parser segments on `=== CORNER <name> ===`)
{per_corner_block}

# 6. Summary + exit
summaryReport -outdir {out_dir}/timing_reports
saveTimingReport -suffix _{stamp} {out_dir}/timing_reports
exit
"""

INNOVUS_SYNTH_TEMPLATE = r"""# ── innovus_timing_<stamp>.tcl — Innovus integrated STA, post-synth (cadence_harness) ──
# Auto-rendered. Modern Innovus 25.12 flow on a flat netlist (no saved Innovus design yet).
# The classic `init_design -netlist -lef -top` was REMOVED in 25.12 (IMPTCM-48); this
# template mirrors bb-invoke-innovus — read_physical + read_netlist + MMMC + init_design -setup/-hold.

# 1. Physical (LEF) — tech LEF first so cell LEFs resolve layers
read_physical -lefs {{ {tech_lefs} }}

# 2. Verilog netlist from Genus
read_netlist {netlist}

# 3. MMMC (modern API): constraint_mode + per-corner library_set/rc_corner/delay_corner/
#    analysis_view. Analysis views are NAMED AFTER THE CORNERS so `report_timing -view <c>`
#    resolves in step 6 (D10 fix: a -view was referenced before but never created).
{mmmc_block}

# 4. init_design binds the MMMC views (-netlist/-lef/-top removed in 25.12, IMPTCM-48)
init_design -setup {{ {views} }} -hold {{ {views} }}

# 5. Setup + hold across the views
puts "=== ANALYSIS setup ==="
timeDesign -prefix setup_{stamp} -outdir {out_dir}/timing_reports

puts "=== ANALYSIS hold ==="
timeDesign -hold -prefix hold_{stamp} -outdir {out_dir}/timing_reports

# 6. Per-corner report_timing with markers (parser segments on `=== CORNER <name> ===`)
{per_corner_block}

exit
"""


def mmmc_block_innovus(corners: list[str], sdc_path: str) -> str:
    """Modern Innovus MMMC block for synth mode: one constraint_mode (FUNC + SDC) ×
    per-corner (library_set + rc_corner + delay_corner + analysis_view). Mirrors
    bb-invoke-innovus mmc_tcl(). Innovus 25.12 removed create_corner / update_corner /
    create_view (legacy — abort with TUI errors); the modern API is create_constraint_mode
    / create_library_set / create_rc_corner / create_delay_corner / create_analysis_view.
    Analysis views are named after the corner so `report_timing -view <corner>` resolves
    (D10)."""
    lines = ["# constraint mode + SDC (shared across corners)",
             f"create_constraint_mode -name FUNC -sdc_files [list {sdc_path}]"]
    for c in corners:
        qrc_env, lib_suffix = CORNER_RC.get(c, ("BB_ASAP7_QRC_TT", "*TT*.lib"))
        lines.append(
            f"create_library_set   -name ls_{c}  "
            f"-timing [glob $SC7P5T_28/LIB/NLDM/{lib_suffix}]"
        )
        lines.append(f"create_rc_corner     -name rc_{c}  -qx_tech_file $env({qrc_env})")
        lines.append(
            f"create_delay_corner  -name dc_{c}  -library_set ls_{c} -rc_corner rc_{c}"
        )
        lines.append(
            f"create_analysis_view -name {c}    -constraint_mode FUNC -delay_corner dc_{c}"
        )
    return "\n".join(lines)

# ── engine=tempus ───────────────────────────────────────────────────────────────

TEMPUS_TEMPLATE = r"""# ── tempus_<stamp>.tcl — Tempus sign-off STA (cadence_harness) ──
# Auto-rendered. Documented upgrade path (requires standalone Tempus license).
# On this box run_tempus.py reports ENGINE_NOT_FOUND; caller falls back to engine=innovus.

read_mmmc {mmmc_script}
read_netlist {netlist}
init_design {top_module}
read_sdc {sdc_path}

# Per-corner report_timing with markers (parser segments on `=== CORNER <name> ===`)
{per_corner_block}

exit
"""

MMMC_TEMPLATE = r"""# ── mmmc_<stamp>.tcl — MMMC recipe for Tempus (cadence_harness) ──
# Auto-rendered from references/asap7_cadence_corners.md. One view (FUNC) x N corners x N RC corners.
create_view -name FUNC -type functional

{corner_create_block}

{corner_update_block}
"""


def mmmc_for_tempus(corners: list[str], stamp: str, out_dir: Path) -> str:
    """Render mmmc_<stamp>.tcl next to tempus.tcl and return its path string."""
    create_lines = [f"create_corner -name {c}" for c in corners]
    update_lines = []
    for c in corners:
        qrc_env, lib_suffix = CORNER_RC.get(c, ("BB_ASAP7_QRC_TT", "*TT*.lib"))
        update_lines.append(
            f"update_corner {c} "
            f"-timing {{[glob $SC7P5T_28/LIB/NLDM/{lib_suffix}]}} "
            f"-rc_corner [create_rc_corner -name rc_{c} "
            f"-qx_tech_file $env({qrc_env})]"
        )
    mmmc = MMMC_TEMPLATE.format(
        stamp=stamp,
        corner_create_block="\n".join(create_lines),
        corner_update_block="\n".join(update_lines),
    )
    mmmc_path = out_dir / f"mmmc_{stamp}.tcl"
    mmmc_path.write_text(mmmc)
    return str(mmmc_path)


def per_corner_block(corners: list[str], out_dir: str, engine: str) -> str:
    """Render per-corner report_timing with markers. Works for both engines."""
    lines = []
    for c in corners:
        lines.append(f'puts "=== CORNER {c} ==="')
        if engine == "tempus":
            lines.append(
                f"report_timing -corners {c} -path_type full_clock -delay_type max "
                f"> {out_dir}/setup_{c}.rpt"
            )
            lines.append(
                f"report_timing -corners {c} -path_type full_clock -delay_type min "
                f"> {out_dir}/hold_{c}.rpt"
            )
        else:  # innovus — view name == corner name in the standard MMMC setup
            lines.append(
                f"report_timing -view {c} -late  > {out_dir}/setup_{c}.rpt"
            )
            lines.append(
                f"report_timing -view {c} -early > {out_dir}/hold_{c}.rpt"
            )
    return "\n".join(lines)


def expand(glob_pattern: str) -> list[str]:
    import glob as _g
    return sorted(_g.glob(glob_pattern))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--engine", default="innovus", choices=["innovus", "tempus"])
    ap.add_argument("--mode", default="synth", choices=["synth", "post_pd"])
    ap.add_argument("--netlist", default=None)
    ap.add_argument("--sdc-path", default=None)
    ap.add_argument("--enc-dir", default=None,
                    help="Innovus saved design dir (default designs/<name>/pd/<name>.enc)")
    ap.add_argument("--spef-path", default=None)
    ap.add_argument("--corners", default=None,
                    help="comma-separated; default per --mode")
    ap.add_argument("--tech-lef", default=None, help="Innovus synth mode: tech LEF")
    ap.add_argument("--cell-lef-glob", default=None, help="Innovus synth mode: cell LEF glob")
    ap.add_argument("--lib-glob", default=None, help="Innovus synth mode: liberty glob")
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    reports_dir = out_dir / "timing_reports"
    reports_dir.mkdir(parents=True, exist_ok=True)

    if args.corners:
        corners = [c.strip() for c in args.corners.split(",") if c.strip()]
    else:
        corners = SYNTH_CORNERS if args.mode == "synth" else list(SIGNOFF_CORNERS)

    pcb = per_corner_block(corners, str(reports_dir), args.engine)

    if args.engine == "tempus":
        if not args.netlist or not args.sdc_path:
            raise SystemExit("engine=tempus requires --netlist and --sdc-path")
        mmmc_script = mmmc_for_tempus(corners, args.stamp, out_dir)
        tcl = TEMPUS_TEMPLATE.format(
            stamp=args.stamp, mmmc_script=mmmc_script, netlist=args.netlist,
            top_module=args.top_module, sdc_path=args.sdc_path, per_corner_block=pcb,
            out_dir=str(out_dir),
        )
        out = out_dir / f"tempus_{args.stamp}.tcl"
        out.write_text(tcl)
        print(str(out))
        return 0

    # engine == innovus
    if args.mode == "post_pd":
        enc_dir = args.enc_dir or f"designs/{args.design_name}/pd/{args.design_name}.enc"
        # .enc is a directory saved by bb-invoke-innovus saveDesign; restore via the
        # shared 3-arg form (cell view enc) — NOT "<enc>.dat" (no such file exists).
        restore_line = restore_design(cell=args.top_module, view="route", enc=enc_dir)
        spef_block = (f"read_spef {args.spef_path}"
                      if args.spef_path else "# no external SPEF — using Innovus extracted RC")
        tcl = INNOVUS_POSTPD_TEMPLATE.format(
            stamp=args.stamp, restore_line=restore_line,
            spef_block=spef_block, per_corner_block=pcb, out_dir=str(out_dir),
        )
    else:  # synth mode, innovus engine — build design from netlist
        if not args.netlist or not args.sdc_path:
            raise SystemExit("innovus synth mode requires --netlist and --sdc-path")
        tech_lef = args.tech_lef or os.environ.get("BB_ASAP7_TECH_LEF", "$SC7P5T_28/techlef_misc/asap7_tech_1x_201209.lef")
        cell_glob = args.cell_lef_glob or os.environ.get("BB_ASAP7_CELL_LEF_GLOB", "$SC7P5T_28/LEF/*.lef")
        # read_physical takes tech + cell LEFs together (tech first). Expand real globs
        # to literal paths; leave $ vars as-is for TCL.
        tech_lefs = expand(tech_lef) or [tech_lef]
        cell_lefs = expand(cell_glob) or [cell_glob]
        all_lefs = tech_lefs + cell_lefs
        # Modern MMMC (per-corner views named after corners) + init_design binds them.
        mmmc = mmmc_block_innovus(corners, args.sdc_path)
        views = " ".join(corners)
        tcl = INNOVUS_SYNTH_TEMPLATE.format(
            stamp=args.stamp,
            tech_lefs=" ".join(all_lefs),
            netlist=args.netlist,
            mmmc_block=mmmc,
            views=views,
            per_corner_block=pcb, out_dir=str(out_dir),
        )

    out = out_dir / f"innovus_timing_{args.stamp}.tcl"
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
