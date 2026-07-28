#!/home/s8/Babel/.venv/bin/python
"""render_jaspergold_tcl.py — Phase 1: render the JasperGold SGL/TCL.

Pure string formatting — no tool invocation. Emits jg_<stamp>.tcl that run_jaspergold.py feeds
to `jaspergold -tcl`.

Cadence note: JasperGold 2026.03 speaks SGL (Sugar-based Generation Language) plus TCL. The
design is read INSIDE the TCL via `read_file -sv -f <file_list>` so the flow is independent of
the command-line `-f` semantics (which parses a command-file, not a design file list). The
runner still passes `-f <file_list>` per the documented invocation for forward compatibility,
but the authoritative read happens here.
"""
from __future__ import annotations
import argparse
from pathlib import Path

COMMON_HEADER = r"""# ── jg_<stamp>.tcl — JasperGold (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_jaspergold_tcl.py.
# mode = {mode}, top = {top_module}

# ── 1. Fresh session ──
clear

# ── 2. Read RTL (file_list.f consumed here, NOT via command-line -f) ──
read_file -sv -f {file_list}

# ── 3. Elaborate top ──
elaborate -top {top_module}

"""

PROPERTY_BLOCK = r"""# ── 4a. Property mode — load SVA, then prove ──
include {sva_file}

# Coverage check first (cheap), then prove all assertions
check_cov
prove -all -time_limit {prove_timeout}s

# ── 5a. Reports ──
report_properties -verbose -file {out_dir}/properties_<stamp>.txt
report_cov -verbose       -file {out_dir}/cov_<stamp>.txt
"""

CDC_BLOCK = r"""# ── 4b. CDC mode — clock/reset setup then check_cdc ──
# clock_domains declarations (one per domain in MAS clock_plan)
{clock_setup}

# Run the formal CDC analysis
check_cdc

# ── 5b. Reports ──
report_cdc -verbose -file {out_dir}/cdc_<stamp>.txt
"""

LINT_BLOCK = r"""# ── 4c. Lint mode ──
checklint

# ── 5c. Reports ──
reportlint -verbose -file {out_dir}/lint_<stamp>.txt
"""

FOOTER = r"""
# ── 6. Summary report (what parse_jaspergold.py reads first) ──
report_properties -file {out_dir}/proof_<stamp>.txt
report_summary    -file {out_dir}/summary_<stamp>.txt

# ── 7. Done ──
exit
"""


def parse_clock_domains(path: str) -> list[tuple[str, str]]:
    """Parse a clock_domains file into [(clk_name, reset_name), ...].

    Accepted formats (one domain per line):
        clk_name reset_name
        clk_name,reset_name
        clk_name (reset_name)
    Lines starting with '#' are comments.
    """
    domains = []
    if not path or not Path(path).is_file():
        return domains
    for line in Path(path).read_text().splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        for sep in [",", "(", " "]:
            if sep in s:
                parts = [p.strip(" )") for p in s.replace("(", " ").replace(")", " ").split() if p.strip()]
                if len(parts) >= 2:
                    domains.append((parts[0], parts[1]))
                elif len(parts) == 1:
                    domains.append((parts[0], "rst_n"))
                break
        else:
            domains.append((s, "rst_n"))
    return domains


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--file-list", required=True)
    ap.add_argument("--top-module", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--mode", required=True, choices=["property", "cdc", "lint"])
    ap.add_argument("--sva-file", default=None)
    ap.add_argument("--clock-domains", default=None,
                    help="path to clock_domains file (mode=cdc)")
    ap.add_argument("--prove-timeout", type=int, default=1800)
    args = ap.parse_args()

    header = COMMON_HEADER.format(
        stamp=args.stamp, mode=args.mode, file_list=args.file_list, top_module=args.top_module)

    if args.mode == "property":
        if not args.sva_file:
            raise SystemExit("mode=property requires --sva-file")
        body = PROPERTY_BLOCK.format(
            sva_file=args.sva_file, prove_timeout=args.prove_timeout,
            out_dir=args.out_dir, stamp=args.stamp)
    elif args.mode == "cdc":
        domains = parse_clock_domains(args.clock_domains or "")
        if not domains:
            # Sensible default — a single clock; CDC engine still validates resets/sync
            domains = [("clk", "rst_n")]
        setup_lines = [f'set_clocks -clock {{"{c}"}} -reset {{"{r}"}}'
                       for (c, r) in domains]
        body = CDC_BLOCK.format(
            clock_setup="\n".join(setup_lines), out_dir=args.out_dir, stamp=args.stamp)
    else:  # lint
        body = LINT_BLOCK.format(out_dir=args.out_dir, stamp=args.stamp)

    tcl = header + body + FOOTER.format(out_dir=args.out_dir, stamp=args.stamp)
    out = Path(args.out_dir) / f"jg_{args.stamp}.tcl"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
