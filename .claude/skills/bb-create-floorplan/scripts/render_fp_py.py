#!/home/s8/Babel/.venv/bin/python
"""render_fp_py.py — Phase 1: render the Innovus floorplan TCL.

Reads MAS.io_ring / pad_list / clock_plan + the Genus netlist path and emits
`floorplan_<stamp>.innovus.tcl`. This is a PURE string render — Innovus itself
is invoked by bb-invoke-innovus (the downstream consumer), NOT by this skill.

Innovus command mapping vs the open-source Magic deck:
  readspice          -> read_netlist
  tech load          -> read_lef + read_tech_lef
  floorplan -util    -> create_floorplan -utilization ... -site asap7sc7p5t
  place_io -side     -> editPin -side ... -pin { ... }
  add_clock_buffer   -> (CTS is ccopt_design, done in bb-invoke-innovus;
                         this skill only declares the clock root pin)
"""
from __future__ import annotations
import argparse
import json
from pathlib import Path

TCL_TEMPLATE = """# ── floorplan_{stamp}.innovus.tcl — Innovus floorplan (cadence_harness) ──
# Auto-rendered by bb-create-floorplan. Do not hand-edit; re-run render_fp_py.py.
# design: {design_name}  top: {top_module}  util: {util}  aspect: {ar}  site: {site}

# ── 1. Read ASAP7 libraries ─────────────────────────────────────────────────
read_tech_lef {tech_lef}
read_lef {{
{cell_lef_lines}
}}

# ── 2. Read Genus netlist ───────────────────────────────────────────────────
read_netlist {netlist_v}

# ── 3. Init design (top module) ─────────────────────────────────────────────
init_design -top {top_module}

# ── 4. Floorplan (utilization + aspect ratio + ASAP7 site) ──────────────────
create_floorplan -utilization {util} -aspect_ratio {ar} -site {site}

# ── 5. IO / pin placement (from MAS.io_ring) ────────────────────────────────
{editpin_block}

# ── 6. Clock root declaration (ccopt runs in bb-invoke-innovus) ─────────────
{clock_root_block}

# save snapshot for bb-invoke-innovus place/cts/route stage
saveDesign {out_dir}/{design_name}_fp_{stamp}.enc
exit
"""


TCL_FRAGMENT_TEMPLATE = """# ── floorplan_{stamp}.innovus.tcl — Innovus floorplan FRAGMENT (cadence_harness) ──
# Auto-rendered by bb-create-floorplan (--fragment). Do not hand-edit; re-run render_fp_py.py.
# SOURCE THIS INSIDE bb-invoke-innovus via `--floorplan-tcl`, AFTER init_design.
#
# It carries ONLY the MAS-derived floorplan + IO pin placement + clock-root hint.
# Deliberately OMITS read_lef / read_netlist / init_design / saveDesign / exit — the
# unified P&R flow already owns library read, init_design, MMMC, power planning
# (addRing/addStripe), and saveDesign. Sourcing a standalone init TCL mid-flow would
# re-init the design and discard the MMMC views (see harness audit 2026-07-08, P0.4).
# design: {design_name}  top: {top_module}  util: {util}  aspect: {ar}  site: {site}

# ── 1. Floorplan (utilization + aspect ratio + ASAP7 site) ──────────────────
create_floorplan -utilization {util} -aspect_ratio {ar} -site {site}

# ── 2. IO / pin placement (from MAS.io_ring) ────────────────────────────────
{editpin_block}

# ── 3. Clock root declaration (ccopt runs in bb-invoke-innovus) ─────────────
{clock_root_block}
"""


def _expand_cell_lefs(cell_lef_glob: str) -> list[str]:
    import glob as _glob
    return sorted(_glob.glob(cell_lef_glob))


def _render_editpin(io_ring: dict) -> tuple[str, int]:
    """Render editPin -side <S> -pin { ... } lines; return (block, total_pins)."""
    lines = []
    total = 0
    side_order = ["N", "S", "E", "W"]
    for side in side_order:
        pins = io_ring.get(side, []) or []
        if not pins:
            continue
        # Expand bus notation rx_data[7:0] is a single port name as a literal;
        # Innovus editPin accepts bus ranges as a single token. Flatten lists.
        flat: list[str] = []
        for p in pins:
            if isinstance(p, str):
                flat.append(p)
            elif isinstance(p, dict):
                name = p.get("name") or p.get("port")
                if name:
                    flat.append(name)
        if not flat:
            continue
        total += len(flat)
        pin_str = " ".join(flat)
        lines.append(f"editPin -side {side} -pin {{ {pin_str} }}")
    return ("\n".join(lines) if lines else "# (no io_ring declared in MAS)"), total


def _render_clock_root(clk_plan: dict, top_module: str) -> str:
    """Render a ccopt clock-root hint; CTS itself runs in bb-invoke-innovus."""
    roots = clk_plan.get("clock_roots") or clk_plan.get("roots") or []
    if not roots:
        clk = clk_plan.get("primary_clock") or "clk"
        return f"# primary clock: {clk}\nset ccopt_clock_root {top_module}/{clk}"
    lines = []
    for r in roots:
        pin = r.get("pin") or r.get("name") or "clk"
        lines.append(f"set ccopt_clock_root {top_module}/{pin}")
    return "\n".join(lines) if lines else "# (no clock_plan in MAS)"


def render_floorplan_tcl(params: dict) -> tuple[str, int]:
    """Return (tcl_text, io_count).

    ``params["fragment"]`` selects the FRAGMENT template: a post-init snippet
    (create_floorplan + MAS editPin + clock root) meant to be sourced inside
    bb-invoke-innovus via ``--floorplan-tcl``. The default (full) template is a
    standalone init+floorplan TCL for direct/preview use.
    """
    editpin_block, io_count = _render_editpin(params.get("io_ring", {}))
    clock_root_block = _render_clock_root(params.get("clock_plan", {}), params["top_module"])

    if params.get("fragment"):
        return TCL_FRAGMENT_TEMPLATE.format(
            stamp=params["stamp"], design_name=params["design_name"],
            top_module=params["top_module"],
            util=params["utilization"], ar=params["aspect_ratio"],
            site=params["core_site"],
            editpin_block=editpin_block, clock_root_block=clock_root_block,
        ), io_count

    cell_lefs = _expand_cell_lefs(params["cell_lef_glob"])
    cell_lef_lines = "\n".join(f"  {l}" for l in cell_lefs) if cell_lefs else "  # (no cell LEF matched)"
    tcl = TCL_TEMPLATE.format(
        stamp=params["stamp"], design_name=params["design_name"],
        top_module=params["top_module"],
        util=params["utilization"], ar=params["aspect_ratio"],
        site=params["core_site"], tech_lef=params["tech_lef"],
        cell_lef_lines=cell_lef_lines, netlist_v=params["netlist_v"],
        editpin_block=editpin_block, clock_root_block=clock_root_block,
        out_dir=params["out_dir"],
    )
    return tcl, io_count


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True, help="render config JSON")
    ap.add_argument("-o", "--out", required=True, help="output TCL path")
    args = ap.parse_args()

    cfg = json.loads(Path(args.config).read_text())
    tcl, io_count = render_floorplan_tcl(cfg)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    # Also emit an io_count sidecar so parse_fp / the guru can read it directly.
    sidecar = out.with_suffix(".iocount")
    sidecar.write_text(str(io_count))
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
