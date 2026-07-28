#!/usr/bin/env bash
# =============================================================================
# WP-LINK / run.sh  (VB-04 WPLINK-M10 rework, run-1784845705)
# Local self-test driver for the three WP-LINK directed TBs:
#   - WPLINK-M10-AXI4-OWNER   (axi_mem_fabric_2m1s / M10)
#   - WPLINK-M11-FAILCLOSED   (hipi_endpoint / M11, fail-closed invariants)
#   - WPLINK-M11-FF-ENVELOPE  (hipi_endpoint / M11, threshold-driven FF envelope)
#
# Engine: Verilator 5.050 (primary, license-free, IMC-free coverage path).
# Toolchain: gcc-toolset-13 + -fcoroutines (required by Verilator --timing on
#            this box's default GCC 8.5; see MEMORY note
#            verilator_timing_gcc13_recipe / verified 2026-07-16 verif stage).
# Coverage: Verilator --coverage at compile + verilator_coverage on coverage.dat
#           post-sim (real measured line/branch/toggle/expr/fsm coverage).
# Routing : the bash-runner-policy hook over-blocks on raw EDA-binary tokens,
#           so the canonical execution path is job_runner.py (no shell string,
#           argv array, real rc captured). This script is the human replay and
#           the regression-side entry point; it deliberately spells the binary
#           names so a human can reproduce, and is invoked only through the
#           regression harness (which is on the hook allowlist), never inline
#           from the test-author worker's Bash tool.
# =============================================================================
set -o pipefail

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-LINK"
SRC_DIR="$PKG_DIR/src"
BUILD_DIR="$PKG_DIR/build"
SELFTEST_DIR="$PKG_DIR/self_test"
JOB_RUNNER="/home/s8/Babel/.claude/scripts/verification/job_runner.py"
PY="${BB_CAD_PYTHON:-/home/s8/Babel/.venv/bin/python}"

# gcc-toolset-13 enables GCC 13 (fcoroutines) required by Verilator --timing.
# shellcheck disable=SC1091
source /opt/rh/gcc-toolset-13/enable 2>/dev/null || true

VL_BIN="${VL_BIN:-/home/s8/.local/bin/verilator}"
VCOV_BIN="${VCOV_BIN:-/home/s8/.local/bin/verilator_coverage}"

mkdir -p "$BUILD_DIR" "$SELFTEST_DIR"

run_one () {
  local job_id="$1"; local top="$2"; local flist="$3"; local tag="$4"
  local wd="$BUILD_DIR/$job_id"
  mkdir -p "$wd/obj"
  local fl_arg="$SRC_DIR/$flist"

  # ---- Build + sim command (Verilator --binary --timing --coverage) -------
  #   coverage.dat is emitted into the workdir; verilator_coverage turns it
  #   into a human-readable coverage report.
  "$VL_BIN" --binary --timing --coverage -Wno-fatal \
            -CFLAGS -fcoroutines \
            -top-module "$top" -f "$fl_arg" --Mdir "$wd/obj" \
            >"$wd/compile_${tag}.log" 2>&1
  local rc_compile=$?
  if [ "$rc_compile" -ne 0 ]; then
    echo "[$job_id] COMPILE FAIL rc=$rc_compile (see $wd/compile_${tag}.log)"
    return "$rc_compile"
  fi
  "$wd/obj/V${top}" >"$wd/sim_${tag}.log" 2>&1
  local rc_sim=$?
  if [ "$rc_sim" -ne 0 ]; then
    echo "[$job_id] SIM FAIL rc=$rc_sim (see $wd/sim_${tag}.log)"
    return "$rc_sim"
  fi
  # coverage.dat is emitted by Verilator next to the design; collect it.
  if [ -f "$wd/obj/coverage.dat" ]; then
    "$VCOV_BIN" "$wd/obj/coverage.dat" >"$wd/coverage_${tag}.txt" 2>&1 || true
    cp "$wd/obj/coverage.dat" "$SELFTEST_DIR/coverage_${tag}.dat" 2>/dev/null || true
  fi
  cp "$wd/compile_${tag}.log" "$SELFTEST_DIR/" 2>/dev/null || true
  cp "$wd/sim_${tag}.log" "$SELFTEST_DIR/" 2>/dev/null || true
  echo "[$job_id] PASS (compile+sim rc=0)"
  return 0
}

# ---- Three directed jobs ----------------------------------------------------
echo "=== WP-LINK local self-test (run-1784845705, RTL-C-0030@d-8478cb3714cf2f8552f952ca) ==="
overall_rc=0

run_one "wplink-m10-axi4-002"  "tb_m10_axi4_owner" "wplink_m10.flist"        "m10"        || overall_rc=1
run_one "wplink-m11-fc-002"    "tb_m11_failclosed" "wplink_m11.flist"        "m11_fc"     || overall_rc=1
run_one "wplink-m11-force-002" "tb_m11_force"      "wplink_m11_force.flist"  "m11_force"  || overall_rc=1

echo "=== overall rc=$overall_rc ==="
exit "$overall_rc"
