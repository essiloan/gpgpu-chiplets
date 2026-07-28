#!/home/s8/Babel/.venv/bin/python
"""render_verilator_sh.py — Phase 1: render the verilator build+sim+coverage bash script.

Pure string formatting — no tool invocation. Emits run_verilator_<stamp>.sh that
run_verilator.py feeds to `timeout $BB_CAD_TIMEOUT_BB_INVOKE_VERILATOR bash <script>`.

Verilator (5.050, OSS, license-free) is the IMC-free alternative to xcelium+IMC: it compiles
SystemVerilog to C++ and simulates with a C++ testbench, emitting a text coverage.dat that
`verilator_coverage` turns into line/branch/toggle/expr/fsm percentages — no IMC required.

The C++ testbench contract (see assets/tb_template.cpp):
  - #include "V<top>.h", verilated.h, verilated_cov.h
  - drive clk/stimulus, print functional % via printf("Coverage: NN %%\\n") and "TEST PASS"
  - call dut->final() then VerilatedCov::write("coverage.dat") before exit
"""
from __future__ import annotations
import argparse
from pathlib import Path

TEMPLATE = r"""#!/bin/bash
# ── run_verilator_<stamp>.sh — Verilator sim + coverage (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_verilator_sh.py.
set -uo pipefail

if [ -n "$BB_CAD_ENV" ] && [ -f "$BB_CAD_ENV" ]; then source "$BB_CAD_ENV" >/dev/null 2>&1; fi

cd "{work_dir}"

OBJ_DIR="{obj_dir}"

# ── 1. Verilator compile + build (coverage instrumentation on) ──
verilator --cc --exe --build \
  --top-module {top_module} \
  --coverage \
  -Mdir "$OBJ_DIR" \
  {rtl_files} \
  {tb_cpp} \
  --build-jobs 1
rc_build=$?
if [ $rc_build -ne 0 ]; then
  echo "VERILATOR_BUILD_FAILED:$rc_build"
  echo "exit:$rc_build"
  exit $rc_build
fi

# ── 2. Simulate (the C++ TB drives stimulus + writes coverage.dat) ──
"$OBJ_DIR/V{top_module}"
rc_sim=$?

# ── 3. Coverage report (verilator_coverage reads coverage.dat → text summary) ──
if [ -f coverage.dat ]; then
  verilator_coverage coverage.dat > cov_summary_{stamp}.rpt 2>&1
else
  echo "VERILATOR_NO_COVERAGE_DAT: TB did not write coverage.dat" > cov_summary_{stamp}.rpt
fi

echo "VERILATOR_RUN_COMPLETE"
echo "exit:$rc_sim"
# Propagate the SIM return code as the script's exit status. A non-zero sim rc (crash,
# assertion abort, non-zero return from the C++ TB) must NOT be masked by the coverage
# report or the trailing echoes succeeding (verification refactor §15.5 / NEG-006).
exit $rc_sim
"""


def _absolutize(p: str, file_list_path: Path) -> str:
    """Resolve a file_list/TB path to absolute so the rendered script's `cd work_dir`
    cannot break relative paths.

    Resolution order: absolute passthrough; else CWD (the agent's invocation dir, where
    relative design-root paths like `rtl/foo.sv` are meaningful); else the file_list's own
    directory. A non-existent path falls through to the CWD-resolved absolute so verilator
    emits a clear not-found error instead of a confusing post-`cd` relative-path failure.
    """
    pp = Path(p)
    if pp.is_absolute():
        return str(pp)
    cwd_resolved = pp.resolve()
    if cwd_resolved.exists():
        return str(cwd_resolved)
    fl_resolved = (file_list_path.parent / pp).resolve()
    if fl_resolved.exists():
        return str(fl_resolved)
    return str(cwd_resolved)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--file-list", required=True, help="RTL file_list.f (one .sv path per line)")
    ap.add_argument("--tb-cpp", required=True, help="C++ testbench path (drives the DUT)")
    ap.add_argument("--top-module", required=True, help="DUT top module (binary will be V<top>)")
    ap.add_argument("--out-dir", required=True, help="verilator work dir (absolute)")
    ap.add_argument("--stamp", required=True)
    args = ap.parse_args()

    out_dir = Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    fl_path = Path(args.file_list)
    rtl = [_absolutize(l.strip(), fl_path) for l in fl_path.read_text().splitlines()
           if l.strip() and not l.strip().startswith("+")]
    if not rtl:
        raise SystemExit("file_list has no .sv source lines")

    script = TEMPLATE.format(
        stamp=args.stamp,
        work_dir=str(out_dir),
        obj_dir=str(out_dir / "obj_dir"),
        top_module=args.top_module,
        rtl_files=" ".join(rtl),
        tb_cpp=_absolutize(args.tb_cpp, fl_path),
    )

    out = out_dir / f"run_verilator_{args.stamp}.sh"
    out.write_text(script)
    out.chmod(0o755)
    print(str(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
