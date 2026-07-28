#!/usr/bin/env bash
set -o pipefail
# Wrapper for job JOB-wplink-m10 (argv-run by verification/job_runner.py; gcc13 in-subprocess)
source /home/s8/Babel/.claude/scripts/cadence_env.sh > /dev/null 2>&1 || true
source /opt/rh/gcc-toolset-13/enable > /dev/null 2>&1 || true
WD="$(pwd)"; echo "WORKDIR=$WD"
echo "WRAPPER_START job=JOB-wplink-m10 pkg=WP-LINK top=tb_m10_axi4_owner seed=1 cov_scope=WP-LINK:tb_m10_axi4_owner" > sim.log
echo "TOOL: $( /home/s8/.local/bin/verilator --version 2>&1 | head -1 )" >> sim.log
echo "GXX: $( g++ --version 2>&1 | head -1 )" >> sim.log
echo "FLIST: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-LINK/src/wplink_m10.flist" >> sim.log
echo "COVFLAGS: --coverage-line --coverage-toggle --coverage-user" >> sim.log
echo "NOTES: M10 AXI4 owner; expected finding F02 M10_FF_IDLE_ON_LEGAL" >> sim.log
/home/s8/.local/bin/verilator --binary --timing -Wno-fatal -Wno-WIDTHTRUNC -Wno-TIMESCALEMOD \
  -CFLAGS -fcoroutines -O2 --coverage-line --coverage-toggle --coverage-user \
  --top-module tb_m10_axi4_owner -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-LINK/src/wplink_m10.flist \
  --Mdir "$WD/obj_dir" -CFLAGS -O1 \
  >> build.log 2>&1
RC_BUILD=$?
echo "BUILD_EXIT:$RC_BUILD" >> sim.log
if [ "$RC_BUILD" -ne 0 ]; then
  cat build.log >> sim.log
  echo "VERILATOR_BUILD_FAILED" >> sim.log
  echo "exit:$RC_BUILD" >> sim.log
  exit "$RC_BUILD"
fi
# Sim
"$WD/obj_dir/Vtb_m10_axi4_owner" >> sim.log 2>&1
RC_SIM=$?
echo "SIM_EXIT:$RC_SIM" >> sim.log
echo "VERILATOR_RUN_COMPLETE" >> sim.log
# Coverage merge -> coverage.dat + summary text
if [ -f "$WD/coverage.dat" ]; then :
elif [ -f "$WD/obj_dir/coverage.dat" ]; then cp "$WD/obj_dir/coverage.dat" "$WD/coverage.dat"
  /home/s8/.local/bin/verilator_coverage "$WD/coverage.dat" > "$WD/coverage_summary.txt" 2>&1 || true
else
  echo "NO_COVERAGE_DAT_PRODUCED" > "$WD/coverage_summary.txt"
fi
echo "exit:$RC_SIM" >> sim.log
exit "$RC_SIM"
