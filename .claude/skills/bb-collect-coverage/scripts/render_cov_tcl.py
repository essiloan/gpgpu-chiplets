#!/home/s8/Babel/.venv/bin/python
"""render_cov_tcl.py — Phase 1: render the IMC coverage-report TCL.

Emits `cov_report_<stamp>.tcl` that:
  1. loads Xcelium's cov_work/ coverage data (line/branch/toggle/functional)
  2. writes a summary report (per-metric percentages)
  3. writes the uncovered-bins report (functional bins with hits==0)
  4. writes the instance-level code-coverage report

The TCL is consumed by `imc -covdir <cov_work> -exec <tcl>`. Pure string render.
"""
from __future__ import annotations
import argparse
from pathlib import Path

TCL_TEMPLATE = """# ── cov_report_{stamp}.tcl — IMC coverage report (cadence_harness) ──
# Auto-rendered by bb-collect-coverage. Consumed by: imc -covdir cov_work -exec <tcl>

# load Xcelium cov_work (line/branch/toggle/functional)
load_coverage -domain {{line branch toggle functional}} {cov_work}

# summary: per-metric coverage percentages
report_summary -metric {{line branch toggle functional}} -overwrite > {out_dir}/cov_summary_{stamp}.rpt

# uncovered functional bins (hits == 0)
report_bins -metric functional -level all -uncovered -overwrite > {out_dir}/uncovered_bins_{stamp}.rpt

# instance-level code coverage (line/branch/toggle per module)
report_instance -metric {{line branch toggle}} -overwrite > {out_dir}/code_cov_{stamp}.rpt

# text dump of all metrics for full traceability
report_metric -metric {{line branch toggle functional}} -text -overwrite > {out_dir}/cov_text_{stamp}.rpt

exit
"""


def render_cov_tcl(cov_work: str, out_dir: str, stamp: str) -> str:
    return TCL_TEMPLATE.format(cov_work=cov_work, out_dir=out_dir, stamp=stamp)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cov-work", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--stamp", required=True)
    ap.add_argument("-o", "--out", required=True, help="output TCL path")
    args = ap.parse_args()

    tcl = render_cov_tcl(args.cov_work, args.out_dir, args.stamp)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(tcl)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
