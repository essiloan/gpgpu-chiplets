#!/usr/bin/env bash
set -o pipefail
# Wrapper for job JOB-wpclk-tb (argv-run by verification/job_runner.py; gcc13 in-subprocess)
source /home/s8/Babel/.claude/scripts/cadence_env.sh > /dev/null 2>&1 || true
source /opt/rh/gcc-toolset-13/enable > /dev/null 2>&1 || true
WD="$(pwd)"; echo "WORKDIR=$WD"
echo "WRAPPER_START job=JOB-wpclk-tb pkg=WP-CLK top=tb_wp_clk seed=49181 cov_scope=WP-CLK:tb_wp_clk" > sim.log
echo "TOOL: $( /home/s8/.local/bin/verilator --version 2>&1 | head -1 )" >> sim.log
echo "GXX: $( g++ --version 2>&1 | head -1 )" >> sim.log
echo "FLIST: /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/wp_clk_combined.f" >> sim.log
echo "COVFLAGS: --coverage-line --coverage-toggle --coverage-user" >> sim.log
echo "NOTES: 7 directed tests T01-T07; expected findings F01 M09 B-id F02 M08 gate-open SLVERR" >> sim.log
/home/s8/.local/bin/verilator --binary --timing -Wno-fatal -Wno-WIDTHTRUNC -Wno-TIMESCALEMOD \
  -CFLAGS -fcoroutines -O2 --coverage-line --coverage-toggle --coverage-user \
  --top-module tb_wp_clk -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/wp_clk_combined.f \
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
"$WD/obj_dir/Vtb_wp_clk" >> sim.log 2>&1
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
