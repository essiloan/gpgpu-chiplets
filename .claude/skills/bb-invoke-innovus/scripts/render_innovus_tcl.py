#!/home/s8/Babel/.venv/bin/python
"""render_innovus_tcl.py — Phase 1: render the Innovus TCL for ASAP7 Place&Route.

Pure string formatting — no tool invocation. Emits innovus_<stamp>.tcl that run_innovus.py
feeds to `innovus -no_gui -files`.

Cadence note: Innovus 25.12 unified flow. One TCL chains floorplan → power (ring+stripe) →
place → CTS (ccopt) → route (NanoRoute) → post-route opt → extractRC (Quantus) → timing/DRC
→ saveDesign → streamOut. MMMC is 3 corners (ss/tt/ff) per asap7_cadence_corners.md. This
single skill replaces the open-source Magic + QRouter + KLayout trio.

`--action` filters which phase blocks emit (canonical order preserved) so a caller can run a
subset (e.g. just `verify_drc` on a restored design via `--restore-design`).
"""
from __future__ import annotations
import argparse
import glob
import os
import sys
from pathlib import Path

HARNESS_ROOT = Path(__file__).resolve().parents[4]
_SCRIPTS = HARNESS_ROOT / ".claude" / "scripts"
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))
from cadence_tcl_helpers import restore_design_overwrite

# ASAP7 MMMC corner → (lib glob basename, qrc glob basename, rc_corner name).
# See .claude/references/asap7_cadence_corners.md (canonical sign-off set).
CORNERS = {
    "ss_0p72v_100c": ("*SS*.lib", "qrcTechFile_typ03_scaled4xV06", "rcSS"),
    "tt_0p77v_25c":  ("*TT*.lib", "qrcTechFile_typ03_scaled4xV06", "rcTT"),
    "ff_0p88v_m40c": ("*FF*.lib", "qrcTechFile_typ03_scaled4xV06", "rcFF"),
}

# Canonical ASAP7 Innovus flow order. Each name maps to a section builder below.
# Stage-0 refactor: the old monolithic `streamout` block (defOut+saveDesign+streamOut) is
# split into three atomic actions — `defout`, `save_checkpoint`, `streamout` (GDS only) —
# plus `write_postroute_netlist` and `restore` (checkpoint-based worker entry). `init` and
# `restore` are alternative DB-load steps (fresh vs checkpoint); both are skipped by the
# canonical-order loop and emitted explicitly once. See refactor plan §13.1.
ALL_ACTIONS = ["init", "restore", "floorplan", "place", "cts", "route", "opt", "extract",
               "defout", "save_checkpoint", "write_postroute_netlist", "streamout", "verify_drc"]

# Legacy monolithic action set — reproduces the pre-refactor TCL byte-for-byte (the three
# split output actions in sequence emit the same defOut→saveDesign→streamOut as the old
# streamout_block). This is the default so `/bba-guru-pd` legacy flow is unchanged.
LEGACY_DEFAULT_ACTIONS = ["init", "floorplan", "place", "cts", "route", "opt", "extract",
                          "defout", "save_checkpoint", "streamout", "verify_drc"]

# Named profiles consumed by the split PD workers (Stage 1). Each resolves to an action list.
# Workers restore an immutable checkpoint and run only their domain's actions; only the
# mutating owners (floorplan/implementation) save_checkpoint. See plan §13.1/§8.
PROFILES = {
    "legacy_full":       LEGACY_DEFAULT_ACTIONS,
    "floorplan":         ["init", "floorplan", "save_checkpoint"],
    "implementation":    ["restore", "place", "cts", "route", "opt", "defout",
                          "write_postroute_netlist", "save_checkpoint"],
    "implementation_eco": ["restore", "opt", "defout", "write_postroute_netlist", "save_checkpoint"],
    "extract":           ["restore", "extract"],
    "physverify":        ["restore", "verify_drc"],
    "release_candidate": ["restore", "defout", "streamout"],
}


def _glob(prefix: str, pattern: str) -> str:
    """Emit a TCL `[glob <prefix>/<pattern>]` so Innovus expands wildcards at run time."""
    return f"[glob {prefix}/{pattern}]"


def _qrc_expr(sc_root: str, corner: str, default_name: str) -> str:
    """Return the QRC tech-file expression for a corner.

    ASAP7 r28 on Chiplet_Server only ships typ03 QRC files, so all corners
    default to the same calibrated file unless BB_ASAP7_QRC_SS/TT/FF overrides
    are provided.
    """
    env_by_corner = {
        "ss_0p72v_100c": "BB_ASAP7_QRC_SS",
        "tt_0p77v_25c": "BB_ASAP7_QRC_TT",
        "ff_0p88v_m40c": "BB_ASAP7_QRC_FF",
    }
    raw = os.environ.get(env_by_corner.get(corner, "")) or os.environ.get("BB_ASAP7_QRC_TECH_FILE")
    if raw:
        raw = os.path.expandvars(os.path.expanduser(raw))
        return _glob_wrap(raw) if _is_glob(raw) else raw
    return _glob(f"{sc_root}/qrc", default_name)


def _resolve_existing_path(raw: str, purpose: str) -> str:
    """Resolve user/env paths, then fail fast before rendering a tool script."""
    p = Path(os.path.expandvars(os.path.expanduser(raw)))
    candidates = [p] if p.is_absolute() else [Path.cwd() / p, HARNESS_ROOT / p]
    candidates = list(dict.fromkeys(candidates))
    for c in candidates:
        if c.is_file():
            return str(c.resolve())
    searched = ", ".join(str(c) for c in candidates)
    raise SystemExit(f"{purpose} not found: {raw} (searched: {searched})")


def header_block(sc_root: str, stamp: str, design_name: str) -> str:
    return (
        f"# ── innovus_{stamp}.tcl — ASAP7 Innovus P&R (cadence_harness) ──\n"
        f"# Auto-rendered. Do not hand-edit; re-run render_innovus_tcl.py.\n"
        f"set PDK     $env(ASAP7_ROOT)\n"
        f"set SC      \"{sc_root}\"\n"
        f"set DESIGN  {design_name}\n"
        f"set TOP     {design_name}\n"
    )


def init_block(args, lef_list_tcl: str, mmc_tcl: str) -> str:
    """MMMC corners → init_design → read_sdc. Skipped entirely if --restore-design given."""
    if args.restore_design:
        # Subset action on an already-saved DB: skip LEF/MMMC/init_design, restoreDesign instead.
        return (
            f"# ── init (restore) ──────────────────────────────────────────\n"
            f"{restore_design_overwrite(args.restore_design)}\n"
        )
    # Modern Innovus 25.12 flow: the classic `init_design -netlist -lef -top` was
    # REMOVED (IMPTCM-48 — init_design is now timing-only, takes -setup/-hold views).
    # The P&R design is loaded via read_physical (LEF) + read_netlist (Verilog), then
    # init_design binds the MMMC views. CPF (if any) is read via read_power_intent.
    #
    # LICENSE: ASAP7 is 7nm = advanced-node; `read_physical`/`loadLefFile` on its tech LEF
    # checks out the Innovus_7nm_Opt (INVS07) option. The entitlement was renewed 2026-07-09
    # to add INVS07 — this init sequence is now VERIFIED on this box (read_physical on the
    # tech LEF returns clean with an explicit `invs_7nm` checkout; no IMPLIC-90, no segfault).
    # If INVS07 ever lapses (all features expire 31-jul-2026), `read_physical` will fail with
    # IMPLIC-90/IMPLF-253 + exit 139 and run_innovus.py surfaces INNOVUS_ADN_LICENSE_BLOCKED.
    cpf_line = f"read_power_intent {args.cpf}\n" if args.cpf else ""
    views = " ".join(args.corners)
    return (
        f"# ── 1. read_physical (LEF) + read_netlist (Verilog) ────────────────\n"
        f"#    Classic `init_design -netlist -lef -top` was REMOVED in 25.12 (IMPTCM-48).\n"
        f"# LICENSE OK: Innovus_7nm_Opt (INVS07) added 2026-07-09; read_physical on ASAP7\n"
        f"#    verified clean (invs_7nm checkout, no IMPLIC-90). Lapse → INNOVUS_ADN_LICENSE_BLOCKED.\n"
        f"{cpf_line}"
        f"read_physical -lefs {{ {lef_list_tcl} }}\n"
        f"read_netlist {args.netlist}\n"
        f"\n"
        f"# ── 2. MMMC (modern API): constraint_mode × per-corner analysis_view ──\n"
        f"#    Innovus 25.12 has NO create_corner/update_corner/create_view (legacy).\n"
        f"#    Views named after corners → report_timing -view <corner> resolves (H2 fix).\n"
        f"{mmc_tcl}\n"
        f"\n"
        f"# ── 3. init_design — bind MMMC views + finalize (-netlist/-lef/-top removed) ──\n"
        f"#    SDC is bound via create_constraint_mode above.\n"
        f"init_design -setup {{ {views} }} -hold {{ {views} }}\n"
    )


def floorplan_block(args) -> str:
    if getattr(args, "floorplan_tcl", None):
        # MAS-derived floorplan + IO placement fragment from bb-create-floorplan --fragment.
        # Sourced AFTER init_design; the fragment owns create_floorplan + editPin +
        # ccopt_clock_root. Power planning (addRing/addStripe) still runs below so the
        # unified flow keeps ownership of layer/strap choices.
        core = (
            f"# ── 4. Floorplan + IO placement (from MAS via bb-create-floorplan) ──\n"
            f"# Sourcing MAS-derived fragment; auto floorplan/pin-spread suppressed.\n"
            f"source {args.floorplan_tcl}\n"
        )
    else:
        core = (
            f"# ── 4. Floorplan ──────────────────────────────────────────────\n"
            f"floorplan -core_margin {args.core_margin} \\\n"
            f"          -site {args.site} \\\n"
            f"          -util {args.util}\n"
            f"\n"
            f"# IO pin constraints (ASAP7 has no full IO-pad lib → pin plan, not pad plan)\n"
            f"editPin -fixOverlap 1 -unit MICRON -spreadDirection clockwise \\\n"
            f"        -side Top -layer 9 -spreadType center -spacing 0.2 \\\n"
            f"        -pin [list clk]\n"
            f"editPin -fixOverlap 1 -side Bottom -layer 8 \\\n"
            f"        -pin [dbGet top.allIos.name]\n"
        )
    return core + (
        "\n"
        "# ── 5. Power ring + stripes (M8 horizontal, M9 vertical) ───────\n"
        "addRing -nets {VDD VSS} \\\n"
        "        -width 0.5 -spacing 0.2 \\\n"
        "        -layer {top M9 bottom M9 left M8 right M8}\n"
        "\n"
        "addStripe -nets {VDD VSS} -layer M8 \\\n"
        "          -width 0.5 -spacing 0.5 -set_to_set_distance 10 \\\n"
        "          -start_with first\n"
        "addStripe -nets {VDD VSS} -layer M9 \\\n"
        "          -width 0.5 -spacing 0.5 -set_to_set_distance 10 \\\n"
        "          -start_with first\n"
    )


def place_block() -> str:
    return (
        "# ── 6. Placement ──────────────────────────────────────────────\n"
        "setPlaceMode -congEffort medium -timingDriven true \\\n"
        "             -place_global_reorder_chain true\n"
        "placeDesign\n"
    )


def cts_block() -> str:
    return (
        "# ── 7. CTS (ccopt, useful skew enabled) ───────────────────────\n"
        "setCTSMode -engine ck \\\n"
        "           -useExclusiveRoutes false \\\n"
        "           -updateClockPhase delay\n"
        "createCTSFile -out ccopt.spec.tcl\n"
        "ccopt_design\n"
    )


def route_block() -> str:
    # M1 reserved for intra-cell, M8/M9 reserved for power → signal range M2..M7
    return (
        "# ── 8. Routing (NanoRoute, timing+SI driven) ──────────────────\n"
        "#    M2..M7 signal range — M1 intra-cell, M8/M9 power (see Gotcha).\n"
        "setNanoRouteMode -routeBottomRoutingLayer M2 \\\n"
        "                 -routeTopRoutingLayer M7\n"
        "setNanoRouteMode -routeWithTimingDriven true \\\n"
        "                 -routeWithSiDriven true\n"
        "setNanoRouteMode -droutePostRouteSpreadWire true\n"
        "routeDesign\n"
    )


def opt_block() -> str:
    return (
        "# ── 9. Post-route opt (fixDRC + useful skew) ──────────────────\n"
        "setOptMode -fixDRC true -fixFanoutLoad true \\\n"
        "           -usefulSkew CCC -expandScanReorder true\n"
        "optDesign -postRoute -expandedViews\n"
    )


def extract_block(args) -> str:
    return (
        f"# ── 10. RC extraction (Quantus via extractRC) ─────────────────\n"
        f"extractRC\n"
        f"\n"
        f"# ── 11. Timing reports (per-corner setup+hold) ────────────────\n"
        f"timeDesign -prefix postRoute\n"
        f"timeDesign -prefix postRoute -hold\n"
        f"report_timing -path_type full_clock -delay_type max > {args.out_dir}/setup_{args.stamp}.rpt\n"
        f"report_timing -path_type full_clock -delay_type min > {args.out_dir}/hold_{args.stamp}.rpt\n"
        f"reportArea  > {args.out_dir}/area_{args.stamp}.rpt\n"
    )


def restore_block(args) -> str:
    # Load a previously-saved .enc checkpoint (split-flow worker entry). The worker does
    # NOT re-init: it restores the immutable physical checkpoint produced by the mutating
    # owner, then runs only its domain's read-only actions (plan §7.4/§13.1).
    if not getattr(args, "restore_design", None):
        raise SystemExit("restore action requires --restore-design <enc>")
    return (
        f"# ── restore physical checkpoint ─────────────────────────────\n"
        f"# Read-only entry for a closure worker — do NOT re-init or mutate.\n"
        f"{restore_design_overwrite(args.restore_design)}\n"
    )


def defout_block(args) -> str:
    defe = f"{args.out_dir}/{args.design_name}.def"
    return (
        f"# ── defOut (routed DEF) ──────────────────────────────────────\n"
        f"defOut -floorplan -placement -routing {defe}\n"
    )


def save_checkpoint_block(args) -> str:
    enc = f"{args.out_dir}/{args.design_name}.enc"
    return (
        f"# ── saveDesign (immutable physical checkpoint) ──────────────\n"
        f"# Only a mutating owner (floorplan/implementation) writes this; closure workers\n"
        f"# restore it read-only. Stage-0 decouples saveDesign from streamOut (plan §4.1).\n"
        f"saveDesign {enc}\n"
    )


def write_postroute_netlist_block(args) -> str:
    net = f"{args.out_dir}/{args.design_name}_postroute.v"
    return (
        f"# ── write post-route logical netlist (LEC revised side) ─────\n"
        f"# The LEC worker's revised_netlist_hash must equal this file's sha256 at fan-in.\n"
        f"writeNetlist {net}\n"
    )


def streamout_block(args, gds_dir: str) -> str:
    # Stage-0 split: streamOut emits the GDS only. defOut + saveDesign are separate actions
    # now (defout_block / save_checkpoint_block). legacy_full runs all three in sequence so
    # the monolithic flow is byte-compatible with the pre-refactor combined block.
    gds = f"{gds_dir}/{args.design_name}.gds"
    return (
        f"# ── streamOut (GDSII) ───────────────────────────────────────\n"
        f"streamOut {gds} \\\n"
        f"          -mapFile {args.streamout_map} \\\n"
        f"          -merge [glob $SC/GDS/*.gds] \\\n"
        f"          -units 1000 -libName asap7\n"
    )


def verify_drc_block(args) -> str:
    return (
        f"# ── 13. DRC / connectivity verify ─────────────────────────────\n"
        f"verify_drc -limit 1000 > {args.out_dir}/drc_{args.stamp}.rpt\n"
        f"verifyConnectivity -noAntenna -error 1000 > {args.out_dir}/conn_{args.stamp}.rpt\n"
        f"summaryReport -outfile {args.out_dir}/summary_{args.stamp}.rpt\n"
    )


def mmc_tcl(args, sc_root: str) -> str:
    """Modern Innovus MMMC: one constraint_mode (FUNC + SDC) × per-corner
    (library_set + rc_corner + delay_corner + analysis_view named after the corner).

    Innovus 25.12 has NO create_corner / update_corner / create_view (those are legacy
    and abort with TUI errors). The modern API is create_constraint_mode /
    create_library_set / create_rc_corner / create_delay_corner / create_analysis_view.
    Analysis views are named after the corner so `report_timing -view <corner>` resolves
    (consumed by bb-invoke-tempus --engine innovus post-PD). See harness audit H2.
    """
    lines = ["# constraint mode + SDC (shared across corners)"]
    lines.append(f"create_constraint_mode -name FUNC -sdc_files [list {args.sdc}]")
    for c in args.corners:
        if c not in CORNERS:
            raise SystemExit(f"unknown corner '{c}' — known: {list(CORNERS)}")
        lib_g, qrc_g, _rc = CORNERS[c]
        lib = _glob(f"{sc_root}/LIB/NLDM", lib_g)        # TCL [glob .../NLDM/*SS*.lib]
        qrc = _qrc_expr(sc_root, c, qrc_g)
        ls, rcc, dc = f"ls_{c}", f"rc_{c}", f"dc_{c}"
        lines.append(f"create_library_set   -name {ls}  -timing {lib}")
        lines.append(f"create_rc_corner     -name {rcc} -qx_tech_file {qrc}")
        lines.append(f"create_delay_corner  -name {dc}  -library_set {ls} -rc_corner {rcc}")
        lines.append(f"create_analysis_view -name {c}   -constraint_mode FUNC -delay_corner {dc}")
    return "\n".join(lines)


def _is_glob(p: str) -> bool:
    return any(ch in p for ch in "*?[")


def _expand_glob_or_literal(pattern: str, purpose: str) -> list[str]:
    """Expand file globs at render time so Tcl braces cannot suppress `[glob]`."""
    expanded = os.path.expandvars(os.path.expanduser(pattern))
    if _is_glob(expanded):
        matches = sorted(glob.glob(expanded))
        if not matches:
            raise SystemExit(f"no {purpose} matched {pattern}")
        return matches
    return [expanded]


def _lef_list(args, sc_root: str) -> str:
    """TCL list literal with tech LEF FIRST then concrete cell LEF paths."""
    lefs = _expand_glob_or_literal(args.tech_lef, "tech LEF")
    lefs.extend(_expand_glob_or_literal(args.cell_lef, "cell LEF"))
    return " ".join(lefs)


def _glob_wrap(pattern: str) -> str:
    """If pattern contains wildcards, wrap as TCL glob; else return literal."""
    if _is_glob(pattern):
        return f"[glob {pattern}]"
    return pattern


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--netlist", required=True)
    ap.add_argument("--sdc", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--gds-dir", required=True)
    ap.add_argument("--stamp", required=True)

    sc7 = os.environ.get("SC7P5T_28",
                         f"{os.environ.get('ASAP7_ROOT','')}/asap7sc7p5t_28")
    ap.add_argument("--sc-root", default=sc7)
    ap.add_argument("--tech-lef",
                    default=os.environ.get("BB_ASAP7_TECH_LEF",
                                           f"{sc7}/techlef_misc/asap7_tech_1x_201209.lef"))
    ap.add_argument("--cell-lef", default=os.environ.get("BB_ASAP7_CELL_LEF_GLOB",
                                                        f"{sc7}/LEF/*.lef"))
    ap.add_argument("--cpf", default=None)
    ap.add_argument("--corners", default=",".join(CORNERS.keys()),
                    help=f"comma-separated corner subset: {list(CORNERS)}")
    ap.add_argument("--util", type=float, default=0.6)
    ap.add_argument("--core-margin", default="8 8 8 8")
    ap.add_argument("--site", default=os.environ.get("BB_ASAP7_CORE_SITE", "asap7sc7p5t"))
    ap.add_argument("--profile", default=None,
                    help=f"named action preset: {list(PROFILES)} (overrides --action)")
    ap.add_argument("--action", default=",".join(LEGACY_DEFAULT_ACTIONS),
                    help=f"comma-separated phase subset: {ALL_ACTIONS}")
    ap.add_argument("--restore-design", default=None,
                    help="restoreDesign an existing .enc instead of init block (for subset actions)")
    ap.add_argument("--floorplan-tcl", default=None,
                    help="source a bb-create-floorplan FRAGMENT (post-init create_floorplan + "
                         "MAS editPin + ccopt_clock_root) instead of the auto floorplan/pin-spread")
    default_map = os.environ.get(
        "BB_ASAP7_STREAMOUT_MAP",
        f"{os.environ.get('ASAP7_ROOT', '')}/asap7_pdk_r1p7/cdslib/asap7_TechLib_10/asap7_fromAPR_08b.layermap",
    )
    ap.add_argument("--streamout-map", default=default_map)
    args = ap.parse_args()

    args.corners = [c.strip() for c in args.corners.split(",") if c.strip()]
    if args.profile:
        if args.profile not in PROFILES:
            raise SystemExit(f"unknown profile {args.profile!r} — known: {list(PROFILES)}")
        actions = list(PROFILES[args.profile])
    else:
        actions = [a.strip() for a in args.action.split(",") if a.strip()]
    for a in actions:
        if a not in ALL_ACTIONS:
            raise SystemExit(f"unknown action '{a}' — known: {ALL_ACTIONS}")
    if "streamout" in actions:
        args.streamout_map = _resolve_existing_path(args.streamout_map, "streamOut map")
    if "restore" in actions and not getattr(args, "restore_design", None):
        raise SystemExit("profile/action includes 'restore' but --restore-design <enc> not set")
    if args.floorplan_tcl:
        # Fail fast before rendering: the fragment must exist (produced by bb-create-floorplan --fragment).
        args.floorplan_tcl = _resolve_existing_path(args.floorplan_tcl, "floorplan TCL fragment")

    sc_root = args.sc_root
    lef = _lef_list(args, sc_root)
    mmc = mmc_tcl(args, sc_root)

    sections = [header_block(sc_root, args.stamp, args.design_name)]

    # DB-load is special: either a full `init` block (MMMC + init_design) when `init` is in
    # the action list, OR — when --restore-design is given — always emit restoreDesign so a
    # subset action (e.g. just verify_drc) can load a previously-saved .enc without re-init.
    builders = {
        "init":                   lambda: init_block(args, lef, mmc),
        "restore":                lambda: restore_block(args),
        "floorplan":              lambda: floorplan_block(args),
        "place":                  lambda: place_block(),
        "cts":                    lambda: cts_block(),
        "route":                  lambda: route_block(),
        "opt":                    lambda: opt_block(),
        "extract":                lambda: extract_block(args),
        "defout":                 lambda: defout_block(args),
        "save_checkpoint":        lambda: save_checkpoint_block(args),
        "write_postroute_netlist": lambda: write_postroute_netlist_block(args),
        "streamout":              lambda: streamout_block(args, args.gds_dir),
        "verify_drc":             lambda: verify_drc_block(args),
    }
    # DB-load: exactly one of restore (checkpoint) / init (fresh). restore is the split-flow
    # worker entry; init is the legacy/fresh entry. Back-compat: --restore-design without an
    # explicit `restore` action still triggers restore (legacy subset-action behavior).
    if "restore" in actions or (args.restore_design and "init" not in actions):
        sections.append(builders["restore"]())
    elif "init" in actions:
        sections.append(builders["init"]())
    for a in ALL_ACTIONS:  # canonical order regardless of input ordering
        if a in actions and a not in ("init", "restore"):
            sections.append(builders[a]())
    sections.append("exit\n")

    tcl = "\n\n".join(sections)
    out = Path(args.out_dir) / f"innovus_{args.stamp}.tcl"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
