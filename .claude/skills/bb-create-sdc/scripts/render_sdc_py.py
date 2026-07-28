#!/home/s8/Babel/.venv/bin/python
"""render_sdc_py.py — Phase 1: render a MAS-driven SDC constraints file.

ADR-016: SDC derives from MAS, not RTL inference, and NOT from a hardcoded example design.

⚠️ Earlier versions of this file hardcoded a single tinystories_npu design (M00_SystolicArray,
pll_main, isa_if, por_in, wdt_reset_in, …) and ignored mas.json entirely — so every other
design got `get_ports`/`get_pins` references that resolved to nothing and Genus `read_sdc`
errored. This rewrite actually parses mas.json and emits generic, design-agnostic SDC:

  - create_clock for each MAS clock_domains[] entry (freq_mhz → period_ns)
  - set_clock_groups -asynchronous across domains (when >1 clock)
  - set_input/output_delay scaled to the fastest clock period (MAS io_timing overrides)
  - set_false_path / set_multicycle_path from MAS path_exceptions[]
  - set_clock_uncertainty, set_driving_cell, set_load (ASAP7 defaults)

When MAS has no clock_domains, it falls back to a single `clk` at --target-freq (so the
simple-first-run path still works). Writes <out_dir>/<design>.sdc and prints a JSON envelope.
"""
from __future__ import annotations
import argparse
import json
from datetime import datetime
from pathlib import Path

# Conservative ASAP7 first-run defaults.
SETUP_UNCERTAINTY_NS = 0.15
HOLD_UNCERTAINTY_NS = 0.10
OUTPUT_LOAD_PF = 0.01
DRIVING_CELL = "BUF_X1"
DRIVING_PIN = "Z"
HOLD_FLOOR_NS = 0.2


def _load_mas(mas_path: str) -> dict:
    p = Path(mas_path)
    return json.loads(p.read_text()) if p.is_file() else {}


def _period_ns(freq_mhz, fallback_mhz):
    try:
        f = float(freq_mhz)
        return round(1000.0 / f, 4) if f > 0 else round(1000.0 / fallback_mhz, 4)
    except (TypeError, ValueError, ZeroDivisionError):
        return round(1000.0 / fallback_mhz, 4)


def _build_clocks(mas: dict, target_freq: int) -> list[dict]:
    clocks = []
    for cd in mas.get("clock_domains", []) or []:
        if not isinstance(cd, dict):
            continue
        name = cd.get("name")
        if not name:
            continue
        clocks.append({
            "name": name,
            "period": _period_ns(cd.get("freq_mhz") or cd.get("freq"), target_freq),
            "port": cd.get("port") or name,  # MAS clock_domains[].name is the clock port/signal
        })
    if not clocks:
        clocks.append({"name": "clk", "period": _period_ns(target_freq, target_freq), "port": "clk"})
    return clocks


def _io_max_delay(clocks: list[dict], io_timing: dict, io_delay_pct: float) -> float:
    # MAS may override the per-cycle IO budget explicitly.
    for k in ("io_max_delay_ns", "input_setup_max_ns", "setup_max_ns"):
        if isinstance(io_timing.get(k), (int, float)):
            return round(float(io_timing[k]), 4)
    min_period = min(c["period"] for c in clocks) if clocks else 2.0
    return round(min_period * io_delay_pct, 4)


def _io_min_delay(io_timing: dict) -> float:
    for k in ("input_hold_ns", "hold_ns", "io_min_delay_ns"):
        v = io_timing.get(k)
        if isinstance(v, (int, float)):
            return round(float(v), 4)
    return HOLD_FLOOR_NS


def generate_sdc(mas: dict, design_name: str, target_freq: int,
                 io_delay_pct: float, corner: str) -> tuple[str, dict]:
    top = mas.get("top_module", design_name)
    clocks = _build_clocks(mas, target_freq)
    io_timing = mas.get("io_timing") or {}
    max_d = _io_max_delay(clocks, io_timing, io_delay_pct)
    min_d = _io_min_delay(io_timing)
    primary = clocks[0]["name"]

    L: list[str] = []
    L.append("#==============================================================================")
    L.append(f"# {design_name} (top: {top}) — SDC constraints, MAS-derived (ADR-016)")
    L.append("# Source: mas.json clock_domains/io_timing/path_exceptions")
    L.append(f"# Corner: {corner}  | target_freq: {target_freq} MHz  | io_delay_pct: {io_delay_pct}")
    L.append(f"# Generated: {datetime.now().strftime('%Y%m%d_%H%M%S')}")
    L.append("#==============================================================================")
    L.append("")

    # ── Clock definitions ──
    L.append("# ── Clock Definitions ──")
    for c in clocks:
        L.append(f"create_clock -name {c['name']} -period {c['period']} [get_ports {c['port']}]")
    L.append("")

    # ── Async clock groups (>1 clock) ──
    if len(clocks) > 1:
        L.append("# ── Asynchronous clock groups ──")
        grp = " ".join(f"-group [get_clocks {c['name']}]" for c in clocks)
        L.append(f"set_clock_groups -asynchronous {grp}")
        L.append("")

    # ── Input / output delays ──
    L.append(f"# ── IO delays (primary domain {primary}; MAS io_timing overrides applied if present) ──")
    in_ports = io_timing.get("input_ports")
    out_ports = io_timing.get("output_ports")
    # `all_inputs`/`all_outputs` are already collections — do NOT wrap them in get_ports.
    in_tgt = f"[get_ports {{ {' '.join(in_ports)} }}]" if in_ports else "[all_inputs]"
    out_tgt = f"[get_ports {{ {' '.join(out_ports)} }}]" if out_ports else "[all_outputs]"
    L.append(f"set_input_delay  -clock {primary} -max {max_d} {in_tgt}")
    L.append(f"set_input_delay  -clock {primary} -min {min_d} {in_tgt}")
    L.append(f"set_output_delay -clock {primary} -max {max_d} {out_tgt}")
    L.append(f"set_output_delay -clock {primary} -min {min_d} {out_tgt}")
    L.append("")

    # ── Path exceptions from MAS.path_exceptions[] ──
    pe_list = mas.get("path_exceptions", []) or []
    if pe_list:
        L.append("# ── Path exceptions (MAS path_exceptions[]) ──")
        for pe in pe_list:
            if not isinstance(pe, dict):
                continue
            ptype = pe.get("type")
            frm, to = pe.get("from", ""), pe.get("to", "")
            if ptype == "false_path":
                src = f"-from [get_ports {{{frm}}}]" if frm else ""
                dst = f"-to [get_ports {{{to}}}]" if to else ""
                L.append(f"set_false_path {src} {dst}".rstrip())
            elif ptype == "multicycle":
                cyc = pe.get("cycles", 1)
                src = f"-from [get_ports {{{frm}}}]" if frm else ""
                dst = f"-to [get_ports {{{to}}}]" if to else ""
                L.append(f"set_multicycle_path {cyc} -setup {src} {dst}".rstrip())
        L.append("")

    # ── Clock uncertainty / driving cell / load ──
    L.append("# ── Clock uncertainty (first-run relaxed) ──")
    L.append(f"set_clock_uncertainty -setup {SETUP_UNCERTAINTY_NS} [all_clocks]")
    L.append(f"set_clock_uncertainty -hold {HOLD_UNCERTAINTY_NS} [all_clocks]")
    L.append("")
    L.append("# ── Driving cell + load (ASAP7) ──")
    L.append(f"set_driving_cell -lib_cell {DRIVING_CELL} -pin {DRIVING_PIN} [all_inputs]")
    L.append(f"set_load -pin_load {OUTPUT_LOAD_PF} [all_outputs]")
    L.append("")

    meta = {
        "clocks": len(clocks),
        "io_constraints": 4,
        "exceptions": len(pe_list),
        "top_module": top,
        "primary_clock": primary,
    }
    return "\n".join(L), meta


def main() -> int:
    ap = argparse.ArgumentParser(description="Render a MAS-driven SDC file (ADR-016).")
    ap.add_argument("--design", required=True)
    ap.add_argument("--mas-path", required=True, help="path to mas.json")
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--target-freq", type=int, default=500)
    ap.add_argument("--corner", default="tt_0p77v_25c")
    ap.add_argument("--io-delay-pct", type=float, default=0.3)
    ap.add_argument("--stamp", default=None)
    args = ap.parse_args()

    mas = _load_mas(args.mas_path)
    sdc_text, meta = generate_sdc(mas, args.design, args.target_freq, args.io_delay_pct, args.corner)

    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    sdc_file = out_dir / f"{args.design}.sdc"
    sdc_file.write_text(sdc_text)

    result = {
        "artifact_path": str(sdc_file),
        "design_name": args.design,
        "target_freq_mhz": args.target_freq,
        "mas_driven": bool(mas.get("clock_domains")),
        "valid": True,
        "error": None,
        "generated": datetime.now().isoformat(),
        **meta,
    }
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
