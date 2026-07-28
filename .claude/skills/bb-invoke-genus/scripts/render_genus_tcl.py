#!/home/s8/Babel/.venv/bin/python
"""render_genus_tcl.py — Phase 1: render the Genus TCL for ASAP7 synthesis.

Pure string formatting — no tool invocation. Emits genus_<stamp>.tcl that run_genus.py feeds
to `genus -files`.

Cadence note: Genus 25.12 uses the modern `set_db` / `read_lib` / `read_hdl` API (not the
legacy `set_attribute`/`read_sdc`-only flow). MMMC at synth is single-corner (TT); multi-corner
is Tempus's job post-route. PLE is ON (ASAP7 hard requirement).

Stage-0 (synthesis refactor plan §4.1/§4.6/§9.3/S0-03/S0-05):
  * `--candidate-dir` — Genus writes the netlist/SDF/reports into the run-local candidate dir
    (`designs/<name>/synthesis/candidates/logic/SYN-LCxxxx/genus/`), NOT the canonical
    `designs/<name>/synth/`. Canonical promotion is `promote_synth_candidate.py`'s job, post
    fan-in. `--out-dir` stays as a legacy alias (candidate-dir wins when both given).
  * strategy args — only PROVABLE levers are emitted (the prior SKILL claimed retiming/leakage/
    Vt levers the renderer never supported). `--vt-dont-use` / `--clock-gating=approved_insert`
    emit real `set_db` commands (catch-wrapped like PLE so a build-specific API path can never
    block netlist emission); `--retiming` defaults to DISABLED and emits nothing until the
    equivalence worker's SEC capability is verified (§4.6). No "leakage budget" fiction.
"""
from __future__ import annotations
import argparse
import os
from pathlib import Path

TCL_TEMPLATE = r"""# ── genus_<stamp>.tcl — ASAP7 Genus synthesis (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_genus_tcl.py.
# Stage-0 candidate-first: all outputs → {out_dir} (run-local candidate; canonical synth/ is
# promoted later by promote_synth_candidate.py only after fan-in).
set_db lib_search_path [list {lib_search_path}]

# ── 1. Liberty: multi-V_T full read (SLVT/LVT/RVT) so Genus can size cells ──
{read_lib_block}

# ── 2. LEF for PLE via read_physical (tech LEF FIRST, then cell LEFs) ──
#    Genus 25.12 has NO read_lef / read_tech_lef command (those abort with
#    "invalid command name"). Physical LEF is loaded with `read_physical -lefs`,
#    passing ONE TCL list: tech LEF first, then cell LEFs, so cell LEFs can
#    resolve the layers/units the tech LEF defines.
read_physical -lefs {{ {lef_list} }}

# ── 3. Read RTL & elaborate ──
read_hdl -sv {{
{rtl_files}
}}
elaborate {top_module}

# ── 4. PLE (ASAP7 MUST enable) ──
{ple_block}

# ── 5. SDC ──
read_sdc {sdc_path}

# ── 5b. Strategy (Stage-0: only provable levers; retiming disabled until equivalence verified) ──
{strategy_block}

# ── 6. Synthesize ──
set_db syn_global_effort {effort}
syn_gen
syn_map
syn_opt

# ── 7. Reports + outputs (candidate-dir) ──
report_timing > {out_dir}/timing_{stamp}.rpt
report_area   > {out_dir}/area_{stamp}.rpt
report_power  > {out_dir}/power_{stamp}.rpt
# report_summary takes -directory (NOT a `>` redirect; the redirect form aborts
# file processing before write_verilog). Guard with catch so a report hiccup can
# never block netlist emission.
catch {{report_summary -directory {out_dir}}} _bb_summary_rc

# Genus 25.12 has no `write_verilog` (legacy); the modern netlist writer is
# `write_hdl` (alias of write_netlist): `write_hdl [<design|module>] [> file]`.
write_hdl {top_module} > {out_dir}/netlist.v
# write_sdf argument form varies across Genus builds; guard so it can never
# block the already-written netlist (the critical PD input).
catch {{write_sdf -design {top_module} > {out_dir}/{top_module}.sdf}} _bb_sdf_rc

# ── 8. Done ──
exit
"""


def expand_libs(pattern: str) -> list[str]:
    import glob
    return sorted(glob.glob(pattern))


def _strategy_block(top_module: str, vt_allowed: str, vt_dont_use: str,
                    clock_gating: str, retiming: str) -> str:
    """Emit ONLY real, provable Genus levers. Risky set_db paths are catch-wrapped (PLE
    pattern) so a build-specific API mismatch never blocks netlist generation. Retiming
    defaults to disabled (refactor plan §4.6)."""
    lines = [f"# vt_allowed: {vt_allowed or 'SLVT,LVT,RVT'} (read_lib above is full multi-V_T)"]
    if vt_dont_use:
        cells = " ".join(c.strip() for c in vt_dont_use.split(",") if c.strip())
        lines.append(f"catch {{set_db / dont_use {{{cells}}}}} _bb_dont_use_rc")
        lines.append('puts "BB_DONT_USE_RC $_bb_dont_use_rc"')
    else:
        lines.append("# vt_dont_use: (none)")
    if clock_gating == "approved_insert":
        lines.append(f"catch {{set_db [get_db modules {top_module}] lp_clock_gating_insertion true}} _bb_cg_rc")
        lines.append('puts "BB_CLOCK_GATING_RC $_bb_cg_rc"')
    else:
        lines.append("# clock_gating: preserve (no insertion)")
    if retiming == "approved":
        lines.append("# ⚠ RETIMING ENABLED — Conformal SEC/sequence-equivalence guidance REQUIRED (refactor plan §4.6).")
        lines.append(f"catch {{set_db [get_db modules {top_module}] retime true}} _bb_retime_rc")
        lines.append('puts "BB_RETIME_RC $_bb_retime_rc"')
    else:
        lines.append("# retiming: DISABLED (default; equivalence capability not yet verified)")
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--file-list", required=True)
    ap.add_argument("--sdc-path", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--out-dir", default=None,
                    help="legacy output dir (canonical designs/<name>/synth/). Ignored when --candidate-dir is set.")
    ap.add_argument("--candidate-dir", default=None,
                    help="Stage-0 candidate dir (designs/<name>/synthesis/candidates/logic/SYN-LCxxxx/genus/). "
                         "When set, ALL Genus outputs go here and canonical synth/ is NOT touched.")
    ap.add_argument("--stamp", required=True)
    sc7 = os.environ.get("SC7P5T_28",
                         f"{os.environ.get('ASAP7_ROOT','')}/asap7sc7p5t_28")
    ap.add_argument("--lib-glob", default=os.environ.get("BB_GENUS_LIB_GLOB",
                f"{sc7}/LIB/NLDM/*TT*.lib"))
    ap.add_argument("--tech-lef", default=os.environ.get("BB_ASAP7_TECH_LEF",
                f"{sc7}/techlef_misc/asap7_tech_1x_201209.lef"))
    ap.add_argument("--cell-lef-glob", default=os.environ.get("BB_GENUS_CELL_LEF_GLOB",
                os.environ.get("BB_ASAP7_CELL_LEF_GLOB", f"{sc7}/LEF/*.lef")))
    ap.add_argument("--enable-ple", default="true", choices=["true", "false"])
    ap.add_argument("--effort", default="medium", choices=["low", "medium", "high"])
    # Stage-0 strategy args (only provable levers; retiming disabled by default).
    ap.add_argument("--vt-allowed", default="SLVT,LVT,RVT",
                    help="comma-sep V_T set recorded in strategy provenance (read_lib stays full multi-V_T)")
    ap.add_argument("--vt-dont-use", default=None,
                    help="comma-sep cell names to mark dont_use (real Genus lever, emitted before syn_map)")
    ap.add_argument("--clock-gating", default="preserve", choices=["preserve", "approved_insert"])
    ap.add_argument("--retiming", default="disabled", choices=["disabled", "approved"],
                    help="disabled (default) until equivalence SEC capability verified (refactor plan §4.6)")
    args = ap.parse_args()

    out_dir = args.candidate_dir or args.out_dir
    if not out_dir:
        ap.error("provide --candidate-dir (Stage-0) or --out-dir (legacy)")

    libs = expand_libs(args.lib_glob)
    cell_lefs = expand_libs(args.cell_lef_glob)
    rtl = [l.strip() for l in Path(args.file_list).read_text().splitlines() if l.strip() and not l.strip().startswith("+")]

    if not libs:
        raise SystemExit(f"no liberty matched {args.lib_glob} — extract ASAP7 .lib.7z first (see Gotcha)")
    if not cell_lefs:
        raise SystemExit(f"no cell LEF matched {args.cell_lef_glob}")
    if not Path(args.tech_lef).is_file():
        raise SystemExit(f"tech LEF not found: {args.tech_lef}")

    lib_search_path = str(Path(libs[0]).parent)
    read_lib_block = "read_lib {\n" + "\n".join(f"  {l}" for l in libs) + "\n}"
    lef_list = " ".join([args.tech_lef] + cell_lefs)
    ple_block = (
        f'catch {{set_db [get_db modules {args.top_module}] enable_ple true}} _bb_ple_rc\n'
        f'puts "BB_PLE_STATUS $_bb_ple_rc"'
        if args.enable_ple == "true" else "# PLE disabled by caller"
    )
    strategy_block = _strategy_block(args.top_module, args.vt_allowed, args.vt_dont_use,
                                     args.clock_gating, args.retiming)

    tcl = TCL_TEMPLATE.format(
        stamp=args.stamp, lib_search_path=lib_search_path,
        read_lib_block=read_lib_block, lef_list=lef_list,
        rtl_files="\n".join(f"  {r}" for r in rtl), top_module=args.top_module,
        ple_block=ple_block, strategy_block=strategy_block, sdc_path=args.sdc_path,
        effort=args.effort, out_dir=out_dir,
    )
    out = Path(out_dir) / f"genus_{args.stamp}.tcl"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
