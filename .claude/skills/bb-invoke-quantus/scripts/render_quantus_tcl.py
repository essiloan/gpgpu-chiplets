#!/home/s8/Babel/.venv/bin/python
"""render_quantus_tcl.py — Phase 1: render the Quantus QRC extraction TCL (via Innovus).

Pure string formatting — no tool invocation. Emits quantus_<stamp>.tcl.

Reality (cadence_tool_versions.md): `quantus` is NOT on PATH on Chiplet_Server, and the direct
install-tree binary needs wrapper library setup. QRC runs through the Innovus wrapper using
`setExtractRCMode` + `extractRC` + `write_spef`. Standalone Quantus requires a fresh command
signature probe before any future upgrade.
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

TCL_ENC_TEMPLATE = r"""# ── quantus_<stamp>.tcl — QRC parasitic extraction via Innovus (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_quantus_tcl.py.
# NOTE: Chiplet_Server drives QRC through `innovus -no_gui -files`; do not invoke the direct
# install-tree `quantus` binary.
# corner = {corner}, effort = {effort}, qrc_tech_file = {qrc_tech_file}

# ── 1. Restore routed design ──
{restore_line}

# ── 2. Bind QRC tech file for THIS corner ──
set_qrc_tech_file {qrc_tech_file}

# ── 3. Extraction mode ──
setExtractRCMode -engine postRoute -effortLevel {effort}

# ── 4. Extract ──
extractRC

# ── 5. Write SPEF (sign-off output) ──
write_spef {spef_out}

# ── 6. Report (what parse_quantus.py reads) ──
report_rc > {out_dir}/qrc_{stamp}.txt
report_rc_summary > {out_dir}/rc_summary_{stamp}.txt 2>&1

# ── 7. Done ──
exit
"""

TCL_DEF_TEMPLATE = r"""# ── quantus_<stamp>.tcl — QRC extraction via Innovus (DEF input) ──
# Auto-rendered. corner = {corner}, effort = {effort}

# ── 1. Read LEF + DEF ──
read_lef {{
{lef_block}
}}
read_def {def_path}

# ── 2. Bind QRC tech file ──
set_qrc_tech_file {qrc_tech_file}

# ── 3-7. (same as enc flow) ──
setExtractRCMode -engine postRoute -effortLevel {effort}
extractRC
write_spef {spef_out}
report_rc > {out_dir}/qrc_{stamp}.txt
exit
"""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--innovus-enc", default=None)
    ap.add_argument("--def-path", default=None)
    ap.add_argument("--lef-glob", default=os.environ.get("BB_ASAP7_CELL_LEF_GLOB"))
    ap.add_argument("--qrc-tech-file", default=os.environ.get("BB_ASAP7_QRC_TECH_FILE"))
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--corner", required=True)
    ap.add_argument("--effort", default="medium", choices=["low", "medium", "high"])
    args = ap.parse_args()

    if not args.qrc_tech_file or not Path(args.qrc_tech_file).is_file():
        raise SystemExit(f"qrc_tech_file not found: {args.qrc_tech_file}")
    if not args.innovus_enc and not args.def_path:
        raise SystemExit("either --innovus-enc or --def-path is required")

    spef_out = str(Path(args.out_dir) / f"{args.top_module}_{args.corner}.spef")
    Path(args.out_dir).mkdir(parents=True, exist_ok=True)

    if args.innovus_enc:
        enc_path = args.innovus_enc.rstrip("/")
        tcl = TCL_ENC_TEMPLATE.format(
            stamp=args.stamp, corner=args.corner, effort=args.effort,
            qrc_tech_file=args.qrc_tech_file,
            restore_line=restore_design(cell=args.top_module, view="route", enc=enc_path),
            spef_out=spef_out, out_dir=args.out_dir)
    else:
        if not args.lef_glob:
            raise SystemExit("--def-path requires --lef-glob")
        import glob
        lefs = sorted(glob.glob(args.lef_glob))
        if not lefs:
            raise SystemExit(f"no LEF matched {args.lef_glob}")
        lef_block = "\n".join(f"  {l}" for l in lefs)
        tcl = TCL_DEF_TEMPLATE.format(
            stamp=args.stamp, corner=args.corner, effort=args.effort,
            qrc_tech_file=args.qrc_tech_file, def_path=args.def_path,
            lef_block=lef_block, spef_out=spef_out, out_dir=args.out_dir)

    out = Path(args.out_dir) / f"quantus_{args.stamp}.tcl"
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
