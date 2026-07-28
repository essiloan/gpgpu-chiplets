#!/home/s8/Babel/.venv/bin/python
"""render_conformal_do.py — Phase 1: render the Conformal LEC do-file.

Pure string formatting — no tool invocation. Emits lec_<stamp>.do that run_conformal.py feeds
to `lec -dofile`.

Cadence note: Conformal LEC compares a GOLDEN design (RTL or earlier netlist) against a REVISED
design (later netlist). Direction matters — flipping golden/revised hides ECO regressions. The
blackbox modules (FakeRAM2.0, IO cells, hard IPs) MUST be declared with `set_black_box` or LEC
will try to read their internals and report spurious NON-EQUIVALENT points.

Stage-0 (synthesis refactor plan §4.2/S0-01): the GOLDEN side may now be a multi-file RTL
FILE LIST (--golden-file-list), expanded ordered (recursing into nested -f, propagating
defines/includes) — the prior single `--golden-netlist` path treated a `.f` as one verilog
source, so the agent's `golden=RTL/file_list` instruction was unexecutable. A sidecar
lec_<stamp>_golden_manifest.json records the expanded source set + its sha256 so the
equivalence worker can stamp golden_hash into synth_equivalence_report.metrics.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path

DO_TEMPLATE = r"""# ── lec_<stamp>.do — Conformal LEC (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_conformal_do.py.
#
# Run with:  lec -LPGXL -TCLmode -NOGui -Dofile lec_<stamp>.do </dev/null
#   -LPGXL   : check out the OWNED `Conformal_Low_Power_GXL` license (the AI-STUDIO `lec`
#              build otherwise demands the ABSENT `CFMA_Basic` feature and exits 127).
#   -TCLmode : the AI-STUDIO `lec` 25.20-s200 default interpreter rejects even `puts`
#              ("Unknown command"); classic Conformal verbs only resolve under Tcl mode.
#   -NOGui   : headless.
# No trailing `exit` — Tcl-mode `exit` prompts on closed stdin; EOF (</dev/null) exits clean.
#
# golden = {golden_desc}
# revised = {revised_netlist} ({revised_format})

# ── 1. Blackbox declaration (must precede read_design) ──
{blackbox_block}

# ── 2. Read golden design ──
# Single-line, no Tcl braces: under -TCLmode `{{ ... }}` would pass a literal multi-line
# string as one arg and the file would not be found. Probe-verified form:
{golden_read_block}

# ── 3. Read revised design ──
read_design -revised {revised_flag} {revised_netlist}

# ── 4. LEC mode + compared points ──
set_system_mode lec
add_compared_points -all

# ── 5. Compare (the core equivalence proof) ──
compare

# ── 6. Reports (TCLmode uses `redirect <file> {{ <verb> }}`; verbs are underscored) ──
redirect {out_dir}/verification_{stamp}.txt {{ report_verification -verbose }}
redirect {out_dir}/compare_data_{stamp}.txt {{ report_compare_data }}
redirect {out_dir}/statistics_{stamp}.txt {{ report_statistics }}

# Summary report (what parse_conformal.py reads first)
redirect {out_dir}/lec_{stamp}.txt {{ report_verification }}
"""

FORMAT_FLAG = {
    "sv": "-sv", "systemverilog": "-sv", "verilog": "-verilog", "v": "-verilog", "vhdl": "-vhdl",
}


def auto_format(path: str) -> str:
    ext = Path(path).suffix.lower()
    if ext in (".sv", ".svh"):
        return "sv"
    if ext == ".vhd":
        return "vhdl"
    return "verilog"


def expand_file_list(list_path: str, *, seen: set | None = None) -> tuple[list[str], list[str], list[str]]:
    """Expand a Verilog file-list (.f): ordered sources + defines + incdirs. Recurses into
    nested `-f` lists (cycle-safe via `seen`). Skips comments (#, //) and blank lines."""
    seen = seen or set()
    p = Path(list_path)
    if not p.is_file() or str(p.resolve()) in seen:
        return [], [], []
    seen.add(str(p.resolve()))
    sources: list[str] = []
    defines: list[str] = []
    incdirs: list[str] = []
    for raw in p.read_text(errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("//"):
            continue
        toks = line.split()
        i = 0
        while i < len(toks):
            t = toks[i]
            if t in ("-f",):
                if i + 1 < len(toks):
                    s2, d2, inc2 = expand_file_list(toks[i + 1], seen=seen)
                    sources += s2; defines += d2; incdirs += inc2
                i += 2; continue
            if t.startswith("+incdir+"):
                incdirs.append(t[len("+incdir+"):]); i += 1; continue
            if t in ("-define", "+define", "+define+") and i + 1 < len(toks):
                defines.append(toks[i + 1]); i += 2; continue
            if t.startswith("+define+"):
                defines.append(t[len("+define+"):]); i += 1; continue
            if t.startswith("-"):
                i += 1; continue  # unknown flag — skip
            sources.append(t); i += 1
    return sources, defines, incdirs


def _golden_set_hash(sources: list[str], defines: list[str]) -> str:
    import hashlib as h
    body = json.dumps({"sources": sources, "defines": defines}, sort_keys=True)
    return h.sha256(body.encode()).hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--golden-netlist", default=None,
                    help="single golden file (legacy). Mutually exclusive with --golden-file-list.")
    ap.add_argument("--golden-file-list", default=None,
                    help="golden RTL file-list (.f) — expanded ordered (S0-01). Multi-file golden.")
    ap.add_argument("--golden-defines", default=None,
                    help="comma-separated `NAME[=val]` defines for the golden read")
    ap.add_argument("--golden-top", default=None, help="golden top module (recorded in the manifest)")
    ap.add_argument("--revised-netlist", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--golden-format", default=None,
                    choices=["sv", "systemverilog", "verilog", "v", "vhdl", "auto"])
    ap.add_argument("--revised-format", default=None,
                    choices=["sv", "systemverilog", "verilog", "v", "vhdl", "auto"])
    ap.add_argument("--blackbox-list", default=None,
                    help="path to a file listing blackbox module names, one per line")
    args = ap.parse_args()

    if bool(args.golden_netlist) == bool(args.golden_file_list):
        ap.error("provide exactly one of --golden-netlist (single file) or --golden-file-list (.f expansion)")

    rf = args.revised_format if args.revised_format and args.revised_format != "auto" else auto_format(args.revised_netlist)

    # Golden read block + manifest
    golden_manifest = None
    extra_defines = [d.strip() for d in args.golden_defines.split(",")] if args.golden_defines else []
    if args.golden_file_list:
        sources, fdefines, _incdirs = expand_file_list(args.golden_file_list)
        all_defines = sorted(set(fdefines + extra_defines))
        golden_format = args.golden_format if args.golden_format and args.golden_format != "auto" else "verilog"
        gflag = FORMAT_FLAG.get(golden_format, "-verilog")
        if not sources:
            ap.error(f"golden file-list expanded to ZERO sources: {args.golden_file_list}")
        # one-line multi-file read_design (TCLmode-safe); + define lines
        define_lines = "\n".join(f"set_define {d}" for d in all_defines)
        golden_read_block = (define_lines + "\n" if define_lines else "") + \
            f"read_design -golden {gflag} " + " ".join(sources)
        golden_manifest = {
            "golden_source": "file_list", "golden_file_list": args.golden_file_list,
            "golden_sources_expanded": sources, "golden_defines": all_defines,
            "golden_top": args.golden_top, "golden_format": golden_format,
            "golden_hash": _golden_set_hash(sources, all_defines),
        }
        golden_desc = f"{args.golden_file_list} ({len(sources)} files expanded, {len(all_defines)} defines)"
    else:
        gf = args.golden_format if args.golden_format and args.golden_format != "auto" else auto_format(args.golden_netlist)
        golden_read_block = f"read_design -golden {FORMAT_FLAG.get(gf, '-verilog')} {args.golden_netlist}"
        golden_manifest = {
            "golden_source": "single_file", "golden_file": args.golden_netlist,
            "golden_top": args.golden_top, "golden_format": gf,
            "golden_hash": hashlib.sha256(Path(args.golden_netlist).read_bytes()).hexdigest(),
        }
        golden_desc = f"{args.golden_netlist} ({gf})"

    # Blackbox block
    bb_lines = []
    if args.blackbox_list and Path(args.blackbox_list).is_file():
        for line in Path(args.blackbox_list).read_text().splitlines():
            m = line.strip()
            if m and not m.startswith("#"):
                bb_lines.append(f"set_black_box -auto -module {m}")
    blackbox_block = "\n".join(bb_lines) if bb_lines else "# (no blackbox modules declared)"

    do = DO_TEMPLATE.format(
        stamp=args.stamp, golden_desc=golden_desc, revised_netlist=args.revised_netlist,
        revised_format=rf, revised_flag=FORMAT_FLAG.get(rf, "-verilog"),
        golden_read_block=golden_read_block, blackbox_block=blackbox_block, out_dir=args.out_dir,
    )
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    do_path = out_dir / f"lec_{args.stamp}.do"
    do_path.write_text(do)
    # sidecar golden manifest — parse_conformal.py / the equivalence worker reads golden_hash here
    (out_dir / f"lec_{args.stamp}_golden_manifest.json").write_text(json.dumps(golden_manifest, indent=2))
    print(str(do_path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
