#!/bin/bash
# ── run_verilator_<stamp>.sh — Verilator sim + coverage (cadence_harness) ──
# Auto-rendered. Do not hand-edit; re-run render_verilator_sh.py.
set -uo pipefail

if [ -n "$BB_CAD_ENV" ] && [ -f "$BB_CAD_ENV" ]; then source "$BB_CAD_ENV" >/dev/null 2>&1; fi

cd "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784388000/work/rtlc0014_smoke"

OBJ_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784388000/work/rtlc0014_smoke/obj_dir"

# ── 1. Verilator compile + build (coverage instrumentation on) ──
verilator --cc --exe --build \
  --top-module dram_stack_controller \
  --coverage \
  -Mdir "$OBJ_DIR" \
  /home/s8/Babel/designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv \
  /home/s8/Babel/designs/gpgpu_chiplets/rtl/dram/tb/tb_dram_rtlc0013_id_chain.cpp \
  --build-jobs 1
rc_build=$?
if [ $rc_build -ne 0 ]; then
  echo "VERILATOR_BUILD_FAILED:$rc_build"
  echo "exit:$rc_build"
  exit $rc_build
fi

# ── 2. Simulate (the C++ TB drives stimulus + writes coverage.dat) ──
"$OBJ_DIR/Vdram_stack_controller"
rc_sim=$?

# ── 3. Coverage report (verilator_coverage reads coverage.dat → text summary) ──
if [ -f coverage.dat ]; then
  verilator_coverage coverage.dat > cov_summary_c14_unit.rpt 2>&1
else
  echo "VERILATOR_NO_COVERAGE_DAT: TB did not write coverage.dat" > cov_summary_c14_unit.rpt
fi

echo "VERILATOR_RUN_COMPLETE"
echo "exit:$rc_sim"
# Propagate the SIM return code as the script's exit status. A non-zero sim rc (crash,
# assertion abort, non-zero return from the C++ TB) must NOT be masked by the coverage
# report or the trailing echoes succeeding (verification refactor §15.5 / NEG-006).
exit $rc_sim
