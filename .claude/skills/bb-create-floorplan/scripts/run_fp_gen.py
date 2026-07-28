#!/home/s8/Babel/.venv/bin/python
"""run_fp_gen.py — Phase 2 driver: build the render config + invoke render_fp_py.

Reads MAS + netlist path, assembles the render config JSON, calls render_fp_py,
and returns the artifact path + io_count + utilization. No Innovus invocation
here — the TCL is consumed by bb-invoke-innovus (downstream).
"""
from __future__ import annotations
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

REQUIRED_KEYS_FULL = ("top_module", "netlist_v", "tech_lef")
REQUIRED_KEYS_FRAGMENT = ("top_module", "design_name")


def validate_fp_config(cfg: dict) -> tuple[dict | None, str | None]:
    """Fail loudly rather than emitting a TCL with missing inputs."""
    fragment = bool(cfg.get("fragment"))
    required = REQUIRED_KEYS_FRAGMENT if fragment else REQUIRED_KEYS_FULL
    missing = [k for k in required if k not in cfg or not cfg[k]]
    if missing:
        return None, f"CONFIG_MISSING_KEYS: {missing}"
    if not fragment:
        for p in (cfg["netlist_v"], cfg["tech_lef"]):
            if not Path(p).is_file():
                return None, f"FILE_NOT_FOUND: {p}"
    util = cfg.get("utilization", 0.65)
    if not (0 < util < 1):
        return None, f"CONFIG_BAD_UTILIZATION: {util} (must be 0<u<1)"
    ar = cfg.get("aspect_ratio", 1.0)
    if ar <= 0:
        return None, f"CONFIG_BAD_ASPECT_RATIO: {ar}"
    return cfg, None


def build_config(args) -> tuple[dict, str | None]:
    mas_path = Path(args.mas_path)
    if not mas_path.is_file():
        return {}, f"MAS_NOT_FOUND: {mas_path}"
    mas = json.loads(mas_path.read_text())
    cfg = {
        "design_name": args.design_name,
        "top_module": args.top_module,
        "netlist_v": args.netlist_v,
        "tech_lef": args.tech_lef,
        "cell_lef_glob": args.cell_lef_glob,
        "utilization": args.utilization,
        "aspect_ratio": args.aspect_ratio,
        "core_site": args.core_site,
        "stamp": args.stamp,
        "out_dir": args.out_dir,
        "fragment": args.fragment,
        "io_ring": mas.get("io_ring", {}),
        "pad_list": mas.get("pad_list", []),
        "clock_plan": mas.get("clock_plan", {}),
    }
    cfg, err = validate_fp_config(cfg)
    return cfg, err


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mas-path", required=True)
    ap.add_argument("--netlist-v", default=None,
                    help="Genus netlist (required for full mode; unused in --fragment mode)")
    sc7 = os.environ.get("SC7P5T_28",
                         f"{os.environ.get('ASAP7_ROOT','')}/asap7sc7p5t_28")
    ap.add_argument("--tech-lef", default=os.environ.get("BB_ASAP7_TECH_LEF",
                                                        f"{sc7}/techlef_misc/asap7_tech_1x_201209.lef"))
    ap.add_argument("--cell-lef-glob",
                    default=os.environ.get("BB_INNOVUS_CELL_LEF_GLOB",
                        os.environ.get("BB_ASAP7_CELL_LEF_GLOB", f"{sc7}/LEF/*.lef")))
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--utilization", type=float, default=0.65)
    ap.add_argument("--aspect-ratio", type=float, default=1.0)
    ap.add_argument("--core-site", default=os.environ.get("BB_ASAP7_CORE_SITE", "asap7sc7p5t"))
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--fragment", action="store_true",
                    help="emit a post-init floorplan FRAGMENT for sourcing inside "
                         "bb-invoke-innovus via --floorplan-tcl (no read_lef/init_design/saveDesign)")
    args = ap.parse_args()

    cfg, err = build_config(args)
    if err:
        print(json.dumps({"valid": False, "error": err, "stamp": args.stamp}))
        return 0

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    config_path = out_dir / f"gen_fp_{args.stamp}.json"
    config_path.write_text(json.dumps(cfg, indent=2))
    tcl_path = out_dir / f"floorplan_{args.stamp}.innovus.tcl"

    render = Path(__file__).parent / "render_fp_py.py"
    proc = subprocess.run([sys.executable, str(render), "--config", str(config_path),
                           "-o", str(tcl_path)], text=True, capture_output=True)
    log_path = out_dir / f"gen_fp_{args.stamp}.log"
    log_path.write_text(proc.stdout + "\n" + proc.stderr + f"\nexit:{proc.returncode}\n")

    io_count = None
    sidecar = tcl_path.with_suffix(".iocount")
    if sidecar.is_file():
        try:
            io_count = int(sidecar.read_text().strip())
        except ValueError:
            io_count = None

    result = {
        "valid": tcl_path.is_file() and proc.returncode == 0,
        "error": None if tcl_path.is_file() else "render failed",
        "artifact_path": str(tcl_path) if tcl_path.is_file() else None,
        "config_path": str(config_path),
        "log_path": str(log_path),
        "io_count": io_count,
        "utilization": cfg["utilization"],
        "aspect_ratio": cfg["aspect_ratio"],
        "core_site": cfg["core_site"],
        "fragment": args.fragment,
        "stamp": args.stamp,
    }
    print(json.dumps(result, indent=2))
    return 0 if result["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
