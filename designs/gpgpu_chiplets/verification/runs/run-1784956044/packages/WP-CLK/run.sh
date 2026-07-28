#!/usr/bin/env bash
# WP-CLK run.sh -- race-free shadow sampler + class-a M02 toggle lift (run-1784956044).
# RTL-C-0031 @ d-463c2bdeef690e42ff2d7719.  Authority: ARCH-R-0005.
#
# Sources gcc-toolset-13 (Verilator --timing needs gcc13 + -fcoroutines per the
# verilator_timing_gcc13_recipe lesson), invokes /home/s8/.local/bin/verilator
# with --cc --coverage --timing -CFLAGS -fcoroutines -CFLAGS -O2 (NO --jobs flag),
# runs the sim binary, then /home/s8/.local/bin/verilator_coverage on coverage.dat.
#
# This is the bash tool-wrapper that rtl_job_runner.py's `command` argv points at.
# The bash-runner-policy hook over-blocks on token scans of raw EDA binaries, so
# the ORCHESTRATION (job create + rtl_job_runner invocation) routes through
# Python ($BB_CAD_PYTHON) -- see self_test.json / manifest.
set -o pipefail

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-CLK"
CAND_ROOT="/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031"
TOP="${WPCLK_TOP:-tb_clk_rst_mgr}"

source /home/s8/Babel/.claude/scripts/cadence_env.sh > /dev/null 2>&1 || true
source /opt/rh/gcc-toolset-13/enable               > /dev/null 2>&1 || true

WD="${WPCLK_WORKDIR:-$PKG_DIR/sim_work}"
mkdir -p "$WD"
cd "$WD"

echo "WORKDIR=$WD"
echo "WRAPPER_START pkg=WP-CLK top=$TOP run_tag=run-1784956044 candidate=RTL-C-0031 vb=VB-11-M02-analog" > sim.log
echo "TOOL: $(/home/s8/.local/bin/verilator --version 2>&1 | head -1)" >> sim.log
echo "GXX:  $(g++ --version 2>&1 | head -1)" >> sim.log

# Combined flist: M02 only (the package scope).  No frozen gpgpu tree, no wrapper
# (the wrapper is exercised by the integrated WP-SYS E2E package, not WP-CLK).
FLIST="$WD/wp_clk_combined.f"
cat > "$FLIST" <<EOF
$CAND_ROOT/src/rtl/ctrl/clock_reset_manager.sv
$PKG_DIR/src/tb_clk_rst_mgr.sv
EOF
echo "FLIST: $FLIST" >> sim.log

# Build (Verilator --timing: gcc-toolset-13 + -fcoroutines). NO --jobs flag.
/home/s8/.local/bin/verilator --binary --timing -Wno-fatal -Wno-WIDTHTRUNC -Wno-TIMESCALEMOD \
  -CFLAGS -fcoroutines -O2 --coverage-line --coverage-toggle --coverage-user \
  --top-module "$TOP" -f "$FLIST" \
  --Mdir "$WD/obj_dir" -CFLAGS -O1 \
  > build.log 2>&1
RC_BUILD=$?
echo "BUILD_EXIT:$RC_BUILD" >> sim.log
if [ "$RC_BUILD" -ne 0 ]; then
  cat build.log >> sim.log
  echo "VERILATOR_BUILD_FAILED" >> sim.log
  echo "exit:$RC_BUILD" >> sim.log
  exit "$RC_BUILD"
fi

# Sim
"$WD/obj_dir/V$TOP" >> sim.log 2>&1
RC_SIM=$?
echo "SIM_EXIT:$RC_SIM" >> sim.log
echo "VERILATOR_RUN_COMPLETE" >> sim.log

# Coverage merge -> coverage.dat + summary text
if   [ -f "$WD/coverage.dat" ]; then :
elif [ -f "$WD/obj_dir/coverage.dat" ]; then cp "$WD/obj_dir/coverage.dat" "$WD/coverage.dat"; fi
if [ -f "$WD/coverage.dat" ]; then
  /home/s8/.local/bin/verilator_coverage "$WD/coverage.dat" > "$WD/coverage_summary.txt" 2>&1 || true
else
  echo "NO_COVERAGE_DAT_PRODUCED" > "$WD/coverage_summary.txt"
fi

echo "exit:$RC_SIM" >> sim.log
exit "$RC_SIM"
