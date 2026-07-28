#!/usr/bin/env bash
# build_and_sim.sh — Verilator build + sim for M13 candidate-stability (RTL-C-0021)
# Invoked via rtl_job_runner.py (cwd = package src/m13_stability).
#
# Required pitfalls (binding):
#   * Verilator --timing needs gcc-toolset-13 + -CFLAGS -fcoroutines
#   * --public-flat-rw for internal-state visibility + --coverage-* for Vlt coverage
#   * BB_TEST_BEGIN/CHECK/END markers (emitted by TB, parsed by caller)
#   * finite watchdog per scenario (TB-internal cycle_cap; no unbounded loops)
set -u

PKGSRC="$(cd "$(dirname "$0")" && pwd)"
DUT="/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv"
TB_CPP="${PKGSRC}/tb_m13_stability.cpp"
FILELIST="${PKGSRC}/file_list.f"
WORK="${PKGSRC}/work"
mkdir -p "${WORK}"

# gcc-toolset-13 for Verilator --timing + -fcoroutines (binding pitfall #2)
if [ -f /opt/rh/gcc-toolset-13/enable ]; then
  source /opt/rh/gcc-toolset-13/enable
fi

VERILATOR=/home/s8/.local/bin/verilator
cd "${WORK}"

echo "[m13_stability] DUT=${DUT}"
echo "[m13_stability] TB=${TB_CPP}"
echo "[m13_stability] WORK=${WORK}"

# Stale obj_dir moved aside (no rm per binding).
if [ -d obj_dir ]; then
  mv obj_dir "obj_dir.stale.$(date +%s%N)" 2>/dev/null || true
fi

# Step 1: Verilate (CC-only) with --exe so user TB main is recognized.
"${VERILATOR}" --cc --exe --timing --public-flat-rw \
  --coverage-line --coverage-toggle --coverage-user \
  -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-DECLFILENAME \
  -CFLAGS -fcoroutines \
  --top-module hipi_ctrl_cdc_bridge \
  -Mdir "${WORK}/obj_dir" \
  "${TB_CPP}" \
  "${DUT}" \
  2>&1 | tee "${WORK}/verilator_build.log"
VERILATE_RC=${PIPESTATUS[0]}
echo "[m13_stability] verilator cc rc=${VERILATE_RC}"
if [ "${VERILATE_RC}" != "0" ]; then
  echo "BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=0"
  exit "${VERILATE_RC}"
fi

# Step 2: make the binary (Verilator-generated mk links user TB cpp).
make -C "${WORK}/obj_dir" -f Vhipi_ctrl_cdc_bridge.mk Vhipi_ctrl_cdc_bridge 2>&1 | tee -a "${WORK}/verilator_build.log"
BUILD_RC=${PIPESTATUS[0]}
echo "[m13_stability] make rc=${BUILD_RC}"
if [ "${BUILD_RC}" != "0" ]; then
  echo "BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=0"
  exit "${BUILD_RC}"
fi

BIN="${WORK}/obj_dir/Vhipi_ctrl_cdc_bridge"
if [ ! -x "${BIN}" ]; then
  echo "[m13_stability] FATAL: ${BIN} not found"
  echo "BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=0"
  exit 2
fi

# Run sim. VerilatorCov::write("coverage.dat") is called in TB main(); write to WORK.
cd "${WORK}"
"${BIN}" 2>&1 | tee "${WORK}/sim_stdout.log"
SIM_RC=${PIPESTATUS[0]}
echo "[m13_stability] sim rc=${SIM_RC}"

# Locate coverage.dat (written in CWD of sim)
if [ -f "${WORK}/coverage.dat" ]; then
  echo "[m13_stability] coverage.dat at ${WORK}/coverage.dat"
else
  echo "[m13_stability] WARNING: coverage.dat not found at ${WORK}/coverage.dat"
fi

exit "${SIM_RC}"
