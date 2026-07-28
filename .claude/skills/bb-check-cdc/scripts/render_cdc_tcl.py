#!/home/s8/Babel/.venv/bin/python
"""render_cdc_tcl.py — Phase 1: render the JasperGold CDC TCL.

Reads MAS.clock_domains + MAS.cdc_waivers + the RTL file_list and emits a `cdc_<stamp>.tcl`
that runs JasperGold's formal CDC analysis. The emitted commands are verified against the
shipped JasperGold 2026.03 CDC examples
(`doc/example_jasper_apps/CDC/CDC_verilog_example.tcl`).

⚠️ Earlier versions of this renderer emitted a fabricated API that does NOT exist in
JasperGold 2026.03 (`read_sverilog` instead of `analyze`, `check_cdc -include {…}`,
`check_rdc`, `report_cdc -findings`, `report_rdc`, `cdc_waive`, `reset -signal …`,
`set_clock_groups`). Every one of those was rejected command-by-command. This rewrite uses
the real CDC flow: clear → check_cdc -init → analyze -sv → elaborate → config_rtlds params →
clock declarations → config_rtlds -reset → check_cdc -extract → waivers → check_cdc -list
(violations/pairs CSV) → exit.

Pure string formatting — no tool invocation.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path

TCL_TEMPLATE = """# ── cdc_{stamp}.tcl — JasperGold CDC (cadence_harness) ──
# Auto-rendered from MAS.clock_domains + MAS.cdc_waivers by bb-check-cdc.
# API verified against JasperGold 2026.03 CDC examples.
clear -all
check_cdc -init

# ── 1. Analyze RTL ───────────────────────────────────────────────────────────
analyze -sv {rtl_files}

# ── 2. Elaborate top ─────────────────────────────────────────────────────────
elaborate -top {top_module}

# ── 3. CDC setup: treat every declared clock as its own async domain ─────────
config_rtlds -rule -parameter {{all_clocks_sync_by_default = false}}

# ── 4. Declare clocks (from MAS.clock_domains) ───────────────────────────────
{clock_block}

# ── 5. Declare async resets (RDC; from MAS resets if present) ────────────────
{reset_block}

# ── 6. Run CDC analysis ──────────────────────────────────────────────────────
check_cdc -extract

# ── 7. Apply waivers (best-effort — a malformed waiver never aborts the run) ──
{waiver_block}

# ── 8. Reports (CSV — parsed by parse_cdc.py) ────────────────────────────────
check_cdc -list violations -file {out_dir}/cdc_findings_{stamp}.csv -force
check_cdc -list pairs       -file {out_dir}/cdc_pairs_{stamp}.csv -force

exit
"""


def _tcl_sanitize(s: str) -> str:
    """Strip characters that would break TCL brace-quoting (braces/brackets/semis/newlines)."""
    if not s:
        return ""
    for ch in ("{", "}", "[", "]", ";", "\\", "\n", "\r"):
        s = s.replace(ch, " ")
    return s.strip()


def _mas_clocks(mas: dict) -> list[dict]:
    """Extract clock declarations from MAS; tolerate several shapes.

    MAS schema: clock_domains[] = {name, freq_mhz}. period_ns is derived from freq_mhz.
    Older/alternate shapes (clocks[], period_ns) are tolerated too.
    """
    clocks = []
    for c in mas.get("clocks", []) or []:
        if isinstance(c, dict):
            clocks.append(c)
    for cd in mas.get("clock_domains", []) or []:
        if isinstance(cd, dict):
            name = cd.get("name") or cd.get("clock")
            if not name:
                continue
            entry: dict = {"name": name}
            freq = cd.get("freq_mhz") or cd.get("freq")
            if freq:
                try:
                    entry["period_ns"] = round(1000.0 / float(freq), 4)
                except (TypeError, ValueError):
                    pass
            if cd.get("period_ns") is not None:
                entry["period_ns"] = cd["period_ns"]
            clocks.append(entry)
    return clocks


def render_clock_block(clocks: list[dict]) -> str:
    lines = []
    for c in clocks:
        name = c.get("name") or c.get("clock")
        if not name:
            continue
        period = c.get("period_ns") or c.get("period")
        if period:
            lines.append(f"clock {name} -period {period}")
        else:
            lines.append(f"clock {name}")
    return "\n".join(lines) if lines else "# (no clocks declared in MAS — declare them so CDC can domain-partition)"


def render_reset_block(mas: dict) -> str:
    """Real reset declaration: config_rtlds -reset -async <sig> -polarity <low|high>."""
    resets = mas.get("reset_domains") or mas.get("resets") or []
    lines = []
    for r in resets:
        if isinstance(r, dict):
            sig = r.get("signal") or r.get("name")
            if not sig:
                continue
            pol = r.get("polarity", "low")
            pol = "low" if str(pol).lower() in ("low", "0", "active_low", "active-low") else "high"
            lines.append(f"config_rtlds -reset -async {sig} -polarity {pol}")
    return "\n".join(lines) if lines else "# (no resets declared in MAS — RDC will rely on tool inference)"


def render_waiver_block(mas: dict, waiver_file: str | None) -> str:
    """Render MAS cdc_waivers[] as check_cdc -waiver directives + source the heuristic deck.

    The whole section is wrapped in `catch {…}` so a best-effort waiver syntax error never
    aborts the CDC run (the report still prints; unwaived violations then fail the gate).
    """
    inner = ["  # MAS-declared CDC waivers (authoritative — from mas.json cdc_waivers[])"]
    mas_waivers = mas.get("cdc_waivers", []) or []
    if not mas_waivers:
        inner.append("  # (none)")
    for w in mas_waivers:
        if not isinstance(w, dict):
            continue
        sig = _tcl_sanitize(w.get("signal", ""))
        just = _tcl_sanitize(w.get("justification", "MAS cdc_waiver")) or "MAS cdc_waiver"
        if sig:
            inner.append(
                f"  check_cdc -waiver -add -reason MAS -comment {{{just}}} "
                f"-filter [check_cdc -filter -add -regexp -occurrence {{{sig}}}]"
            )
    if waiver_file:
        inner.append("  # heuristic CBB waiver deck (2ff-sync / handshake / gray-code)")
        inner.append(f"  source {waiver_file}")
    body = "\n".join(inner)
    return (f"if {{[catch {{\n{body}\n}} _wmsg]}} {{ puts \"CDC waiver warning: $_wmsg\" }}")


def render_cdc_tcl(
    mas_path: str,
    file_list: str,
    top_module: str,
    design_name: str,
    stamp: str,
    waiver_file: str | None,
    out_dir: str,
) -> str:
    mas = json.loads(Path(mas_path).read_text()) if Path(mas_path).is_file() else {}
    rtl = [l.strip() for l in Path(file_list).read_text().splitlines()
           if l.strip() and not l.strip().startswith("+")]
    clocks = _mas_clocks(mas)
    clock_block = render_clock_block(clocks)
    reset_block = render_reset_block(mas)
    waiver_block = render_waiver_block(mas, waiver_file)

    return TCL_TEMPLATE.format(
        stamp=stamp, design_name=design_name,
        rtl_files=" ".join(rtl) if rtl else "/dev/null  # (empty file list)",
        top_module=top_module,
        clock_block=clock_block,
        reset_block=reset_block,
        waiver_block=waiver_block,
        out_dir=out_dir,
    )


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mas-path", required=True)
    ap.add_argument("--file-list", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--design-name", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--waiver-file", default=None)
    ap.add_argument("-o", "--out", required=True, help="output TCL path")
    args = ap.parse_args()

    waiver = args.waiver_file or os.path.join(
        os.path.dirname(__file__), "..", "assets", "cdc_waiver.tcl"
    )
    waiver = os.path.abspath(waiver)
    if not Path(waiver).is_file():
        waiver = None

    tcl = render_cdc_tcl(
        mas_path=args.mas_path, file_list=args.file_list,
        top_module=args.top_module, design_name=args.design_name,
        stamp=args.stamp, waiver_file=waiver, out_dir=args.out_dir,
    )
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
