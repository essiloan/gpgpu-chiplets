#!/home/s8/Babel/.venv/bin/python
"""render_physverify_tcl.py — Phase 1: render the physical-verification TCL.

Pure string formatting — no tool invocation. Emits physverify_<stamp>.tcl.

Reality (cadence_tool_versions.md): standalone Pegasus / Assura / Calibre are NOT installed on
this box. The PRIMARY engine is Innovus's built-in verify_drc / verifyConnectivity / verifyGeometry.
The renderer emits that TCL for deck=innovus (default). For deck=pegasus|calibre it emits a
documented comment block showing what the external deck run WOULD look like — the runner refuses
to execute it and returns DECK_BINARY_NOT_INSTALLED.

Logical equivalence (RTL↔netlist) is NOT done here; it is delegated to bb-invoke-conformal.
This skill's mode=lvs only runs the physical connectivity check (verifyConnectivity).
"""
from __future__ import annotations
import argparse
import sys
from pathlib import Path

_SCRIPTS = Path(__file__).resolve().parents[4] / ".claude" / "scripts"
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))
from cadence_tcl_helpers import restore_design

INNOVUS_TEMPLATE = r"""# ── physverify_<stamp>.tcl — Innovus built-in DRC/connectivity (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_physverify_tcl.py.
# deck = innovus (PRIMARY; no standalone Pegasus/Calibre on this box)
# mode = {mode}
# NOTE: logical equivalence (RTL↔netlist) is delegated to bb-invoke-conformal.
#       This script only checks PHYSICAL connectivity + geometry + routing DRC.

# ── 1. Restore routed design ──
{restore_line}

# ── 2. DRC (routing rules: spacing, width, via, short/open) ──
verify_drc -limit 10000 -report {out_dir}/drc_{stamp}.rpt
{drc_extra}

# ── 3. Connectivity (every pin/net physically connected) ──
verifyConnectivity -noAntenna -report {out_dir}/conn_{stamp}.rpt

# ── 4. Geometry (shapes legal, no off-grid, no self-intersection) ──
verifyGeometry -noAntenna -report {out_dir}/geom_{stamp}.rpt

# ── 5. Summary (what parse_physverify.py reads first) ──
{summary_block}

# ── 6. Done ──
exit
"""

# When deck=pegasus|calibre, we render a DOCUMENT-ONLY file describing the external run.
# The runner detects deck != innovus and refuses to execute (returns DECK_BINARY_NOT_INSTALLED).
EXTERNAL_DECK_TEMPLATE = r"""# ── physverify_<stamp>.tcl — EXTERNAL deck (NOT RUN on this box) ──
# deck = {deck}
# This box has NO standalone {deck} binary. run_physverify.py refuses this file and returns
# error=DECK_BINARY_NOT_INSTALLED. The intended external invocation is documented below for the
# day a {deck} license is installed.
#
# Pegasus (when licensed):
#   pegasus -svrf {deck_file} -l {lef_files} -g {gds_path} -top {top_module}
# Calibre (when licensed):
#   calibre -drc -hier {deck_file} -layout {gds_path} -top {top_module}
#
# Until then, use deck=innovus (default), which runs Innovus verify_drc/verifyConnectivity.
exit
"""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--innovus-enc", default=None)
    ap.add_argument("--gds-path", default=None)
    ap.add_argument("--deck-file", default=None, help="pegasus .svrf / calibre rule deck (external)")
    ap.add_argument("--lef-files", default=None, help="LEF glob for external deck")
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--deck", default="innovus", choices=["innovus", "pegasus", "calibre"])
    ap.add_argument("--mode", required=True, choices=["drc", "lvs"])
    args = ap.parse_args()

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    if args.deck != "innovus":
        tcl = EXTERNAL_DECK_TEMPLATE.format(
            stamp=args.stamp, deck=args.deck, deck_file=args.deck_file or "<deck_file>",
            lef_files=args.lef_files or "<lef_glob>", gds_path=args.gds_path or "<gds>",
            top_module=args.top_module)
    else:
        if not args.innovus_enc:
            raise SystemExit("deck=innovus requires --innovus-enc")
        # mode=lvs still runs physical connectivity; logical side is Conformal's job.
        summary_lines = [
            f"# DRC report:        {out_dir}/drc_{args.stamp}.rpt",
            f"# Connectivity report:{out_dir}/conn_{args.stamp}.rpt",
            f"# Geometry report:    {out_dir}/geom_{args.stamp}.rpt",
            "# parse_physverify.py tallies violations from these three reports.",
        ]
        drc_extra = "# mode=lvs: logical equivalence is delegated to bb-invoke-conformal." \
            if args.mode == "lvs" else ""
        tcl = INNOVUS_TEMPLATE.format(
            stamp=args.stamp, mode=args.mode,
            restore_line=restore_design(cell=args.top_module, view="route", enc=args.innovus_enc),
            drc_extra=drc_extra,
            summary_block="\n".join(summary_lines),
            out_dir=args.out_dir)

    out = out_dir / f"physverify_{args.stamp}.tcl"
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
