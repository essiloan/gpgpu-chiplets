#!/home/s8/Babel/.venv/bin/python
"""render_xcelium_sh.py — Phase 1: render the bash script that drives Cadence Xcelium (xrun).

Pure string formatting — no tool invocation. Emits run_xcelium_<stamp>.sh that run_xcelium.py
feeds to `timeout $BB_CAD_TIMEOUT_BB_INVOKE_XCELIUM bash <script>`.

Two modes (flags verified against live xrun 26.03-a081 via `xrun -helpall`):
  - rtl  : functional RTL sim  → `xrun -f file_list.f <tb> -top <tb> -sv -uvm -access +rwc
          -timescale 1ns/1ps -coverage all -covworkdir cov_work`
  - gate : gate-level SDF sim  → `xrun -v netlist.v -sdf max:<inst>=<sdf>` (instance annotation)

⚠️ xrun 26.03 has NO `-debug_access+all` (that is VCS/Verdi syntax; xrun uses `-access +rwc`),
NO `-covdir` (it is `-covworkdir`), NO `-defined_vcd_file` (VCD is driven by the testbench via
`$dumpfile`/`$dumpvars`), and NO `-sdf_max`/`-sdf_max_file` (use the `-sdf max:<inst>=<file>`
form). `-coverage none` is also invalid — omit the flag to disable coverage.

Coverage *compilation* happens here (-coverage all populates cov_work/); coverage *collection*
is delegated to bb-collect-coverage (imc -exec). On the current Chiplet_Server `imc` is not
installed, so an optional trailing snapshot report is guarded and emits an explicit skip marker.
"""
from __future__ import annotations
import argparse
from pathlib import Path


def _absolutize_path(p: str) -> str:
    """Resolve a direct path arg (tb/netlist/sdf/tcl) to absolute so the script's
    `cd work_dir` cannot break it. Non-existent paths still return a CWD-absolute form
    so xrun emits a clear not-found error instead of a confusing post-`cd` failure."""
    pp = Path(p)
    return str(pp if pp.is_absolute() else pp.resolve())


def _absolutize_flist(file_list_path: Path, out_dir: Path, stamp: str) -> str:
    """Rewrite file_list.f with absolute source paths so xrun's `-f` resolves every
    entry correctly regardless of the script's `cd work_dir` (rtl entries emitted by
    bba-guru-rtl are design-root-relative). Directives (`+incdir`, `+define`), flags
    (`-f`, `-y`), and comments are preserved verbatim; only bare source paths are
    resolved (CWD first, else the file_list's own directory)."""
    base = file_list_path.parent
    out_lines = []
    for raw in file_list_path.read_text().splitlines():
        l = raw.strip()
        if not l or l.startswith("#") or l.startswith("+") or l.startswith("-"):
            out_lines.append(raw)
            continue
        p = Path(l)
        if not p.is_absolute():
            resolved = None
            for cand in (p.resolve(), (base / p).resolve()):
                if cand.exists():
                    resolved = cand
                    break
            p = resolved or p.resolve()
        out_lines.append(str(p))
    rendered = out_dir / f"file_list_abs_{stamp}.f"
    rendered.write_text("\n".join(out_lines) + "\n")
    return str(rendered)


RTL_TEMPLATE = r"""#!/bin/bash
# ── run_xcelium_<stamp>.sh — Xcelium RTL sim (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_xcelium_sh.py.
set -uo pipefail

# BB_CAD_ENV is sourced by run_xcelium.py *before* this script runs, but we re-source
# defensively so the script is also runnable standalone.
if [ -n "$BB_CAD_ENV" ] && [ -f "$BB_CAD_ENV" ]; then source "$BB_CAD_ENV" >/dev/null 2>&1; fi

cd "{work_dir}"

# ── 1. Xcelium compile + simulate (single xrun call) ──
# Waveform visibility comes from `-access +rwc`; VCD itself is TB-driven ($dumpfile/$dumpvars).
# The real xrun rc is captured and propagated as the SCRIPT's exit status (verification
# refactor §15.2): a trailing `echo` must never mask a sim/compile failure.
xrun \
  -f {file_list} \
  {tb_top} \
  -top {top_module} \
  -sv {uvm_flag}\
  -access +rwc \
  -timescale 1ns/1ps \
  {coverage_flags} \
  -seed {seed} -svseed {seed} \
  -l {log_basename}
rc_xrun=$?

{imc_block}
echo "XCELIUM_RUN_COMPLETE"
echo "exit:$rc_xrun"
exit "$rc_xrun"
"""

GATE_TEMPLATE = r"""#!/bin/bash
# ── run_xcelium_<stamp>.sh — Xcelium gate-level SDF sim (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_xcelium_sh.py.
set -uo pipefail

if [ -n "$BB_CAD_ENV" ] && [ -f "$BB_CAD_ENV" ]; then source "$BB_CAD_ENV" >/dev/null 2>&1; fi

cd "{work_dir}"

# ── 1. Xcelium compile + gate-level simulate with SDF ──
# Gate-level uses the ASAP7 functional Verilog cell models from $SC7P5T_28/Verilog/*.v
# via -y +libext; SDF is back-annotated to the DUT instance with `-sdf max:<inst>=<file>`.
xrun \
  -v {netlist} \
  {tb_top} \
  -top {top_module} \
  -sv \
  -access +rwc \
  -timescale 1ns/1ps \
  {coverage_flags} \
  {sdf_flags} \
  -y $SC7P5T_28/Verilog +libext+.v \
  +rand_seed={seed} \
  -l {log_basename}

{imc_block}
echo "XCELIUM_RUN_COMPLETE"
"""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--file-list", default=None, help="RTL file_list.f (rtl mode)")
    ap.add_argument("--tb-top", required=True, help="testbench source path (e.g. tb/tb_top.sv)")
    ap.add_argument("--top-module", default="tb_top", help="top testbench module name")
    ap.add_argument("--out-dir", required=True, help="sim_results dir (absolute)")
    ap.add_argument("--stamp", required=True)
    ap.add_argument("--mode", default="rtl", choices=["rtl", "gate"])
    ap.add_argument("--netlist", default=None, help="gate-level netlist (gate mode)")
    ap.add_argument("--sdf-path", default=None, help="gate-level SDF (gate mode)")
    ap.add_argument("--sdf-instance", default="/tb_top/dut",
                    help="SDF annotation instance path (e.g. /tb_top/dut)")
    ap.add_argument("--seed", default="1")
    ap.add_argument("--enable-vcd", default="true", choices=["true", "false"],
                    help="advisory only — VCD is emitted by the testbench ($dumpfile/$dumpvars); "
                         "this flag no longer injects an xrun option (no valid one exists)")
    ap.add_argument("--enable-coverage", default="true", choices=["true", "false"])
    ap.add_argument("--uvm", default="false", choices=["true", "false"],
                    help="enable UVM (adds -uvm). DEFAULT false: the gpgpu no-UVM profile "
                         "(ADR-009) must NOT auto-add -uvm. Only a profile that explicitly "
                         "requests UVM sets this true.")
    ap.add_argument("--cov-work", default=None, help="cov_work dir (default <out_dir>/cov_work)")
    ap.add_argument("--imc-report-tcl", default=None,
                    help="if set, append `imc -exec <tcl>` for a snapshot coverage report")
    args = ap.parse_args()

    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    cov_work = args.cov_work or str(out_dir / "cov_work")
    log_basename = f"xrun_{args.stamp}.log"

    # `-coverage none` is INVALID in xrun 26.03 (*F,INVCOT) — to disable coverage, emit no flag.
    coverage_flags = (f"-coverage all -covworkdir {cov_work}"
                      if args.enable_coverage == "true" else "")

    # `-uvm` is added ONLY when the profile explicitly requests UVM. The gpgpu no-UVM
    # profile (ADR-009) must never auto-inject it. Trailing space keeps the template tidy
    # when empty.
    uvm_flag = "-uvm " if args.uvm == "true" else ""

    imc_lines = []
    if args.imc_report_tcl:
        imc_lines.append(
            f"# ── optional snapshot coverage report (full coverage collection: bb-collect-coverage) ──\n"
            f"if command -v imc >/dev/null 2>&1; then\n"
            f"  imc -covdir {cov_work} -exec {_absolutize_path(args.imc_report_tcl)} -batch\n"
            f"else\n"
            f"  echo \"BB_IMC_SNAPSHOT_SKIPPED: imc not found\"\n"
            f"fi"
        )
    imc_block = "\n".join(iml for iml in imc_lines if iml.strip()) if imc_lines else ""

    template = RTL_TEMPLATE if args.mode == "rtl" else GATE_TEMPLATE

    if args.mode == "rtl":
        if not args.file_list:
            raise SystemExit("rtl mode requires --file-list")
        # Absolutize file_list entries into a rendered copy so xrun's `-f` resolves them
        # correctly after the script's `cd work_dir` (rtl emits design-root-relative paths).
        file_list = _absolutize_flist(Path(args.file_list), out_dir, args.stamp)
        script = template.format(
            stamp=args.stamp, work_dir=str(out_dir), file_list=file_list,
            tb_top=_absolutize_path(args.tb_top), top_module=args.top_module,
            coverage_flags=coverage_flags, seed=args.seed, uvm_flag=uvm_flag,
            log_basename=log_basename, imc_block=imc_block,
        )
    else:
        if not args.netlist or not args.sdf_path:
            raise SystemExit("gate mode requires --netlist and --sdf-path")
        # `-sdf max:<inst>=<file>` is the valid xrun 26.03 instance-precise back-annotation form
        # (there is no `-sdf_max`/`-sdf_max_file` — those are VCS/Verdi syntax → *SE,BDOPT).
        sdf_flags = f"-sdf max:{args.sdf_instance}={_absolutize_path(args.sdf_path)}"
        script = template.format(
            stamp=args.stamp, work_dir=str(out_dir), netlist=_absolutize_path(args.netlist),
            tb_top=_absolutize_path(args.tb_top), top_module=args.top_module,
            coverage_flags=coverage_flags,
            sdf_flags=sdf_flags, seed=args.seed,
            log_basename=log_basename, imc_block=imc_block,
        )

    out = out_dir / f"run_xcelium_{args.stamp}.sh"
    out.write_text(script)
    out.chmod(0o755)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
