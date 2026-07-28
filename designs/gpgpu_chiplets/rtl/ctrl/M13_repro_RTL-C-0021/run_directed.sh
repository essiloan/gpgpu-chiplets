#!/usr/bin/env bash
# run_directed.sh — Verilator runner for the M13 directed testbench.
# Closes DEFECT-1 (M13-MAILBOX-ONESHOT) and DEFECT-2 (M13-INFLIGHT-NO-EXIT).
#
# Usage:  bash designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/run_directed.sh
#
# Best-effort; the static worker re-runs slang/Verilator authoritatively.
set -u

# ---- harness env (for BB_CAD_PYTHON if needed) ----
source /home/s8/Babel/.claude/scripts/cadence_env.sh >/dev/null 2>&1 || true

# ---- gcc-toolset-13 needed for Verilator --timing + -fcoroutines ----
if [ -f /opt/rh/gcc-toolset-13/enable ]; then
  source /opt/rh/gcc-toolset-13/enable
fi

VERILATOR=/home/s8/.local/bin/verilator
TB_DIR=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021
DUT=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
TB=${TB_DIR}/tb_m13_mailbox_fsm.sv
WORK=${TB_DIR}/work
mkdir -p "${WORK}"

echo "[run_directed] DUT=${DUT}"
echo "[run_directed] TB=${TB}"
echo "[run_directed] WORK=${WORK}"

# Build with --timing (delay-based TBs) + -fcoroutines (systemc-free timing).
cd "${WORK}"

# Force a clean rebuild every run so a stale obj_dir never masks a DUT change.
if [ -d obj_dir ]; then
  mv obj_dir "obj_dir.stale.$(date +%s%N)"
fi

"${VERILATOR}" --binary --timing --assert -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT \
  -CFLAGS -fcoroutines \
  --top-module tb_m13_mailbox_fsm \
  "${DUT}" "${TB}" 2>&1 | tee "${WORK}/verilator_build.log"
BUILD_RC=${PIPESTATUS[0]}
echo "[run_directed] verilator build rc=${BUILD_RC}"
if [ "${BUILD_RC}" != "0" ]; then
  echo "BB_TEST_END tb_m13_mailbox_fsm FAIL build_rc=${BUILD_RC}"
  exit "${BUILD_RC}"
fi

# Run
OBJ_DIR=$(ls -d obj_dir 2>/dev/null || true)
if [ -z "${OBJ_DIR}" ] || [ ! -x "./obj_dir/Vtb_m13_mailbox_fsm" ]; then
  echo "[run_directed] FATAL: obj_dir/Vtb_m13_mailbox_fsm not found"
  echo "BB_TEST_END tb_m13_mailbox_fsm FAIL no_binary"
  exit 2
fi

./obj_dir/Vtb_m13_mailbox_fsm 2>&1 | tee "${WORK}/sim_stdout.log"
SIM_RC=${PIPESTATUS[0]}
echo "[run_directed] sim rc=${SIM_RC}"

# Summarize markers
echo "---- marker summary ----"
grep -E '^BB_(TEST_BEGIN|CHECK|TEST_END)' "${WORK}/sim_stdout.log" || true

# Verilator returns rc=0 even when the TB calls $finish via the watchdog path.
# Detect explicit FAIL markers so this script's exit code reflects TB verdict.
if grep -q '^BB_TEST_END tb_m13_mailbox_fsm FAIL' "${WORK}/sim_stdout.log"; then
  echo "[run_directed] TB FAIL marker observed; forcing exit 2"
  exit 2
fi
# Also fail if no PASS marker present.
if ! grep -q '^BB_TEST_END tb_m13_mailbox_fsm PASS' "${WORK}/sim_stdout.log"; then
  echo "[run_directed] no PASS marker observed; forcing exit 3"
  exit 3
fi

exit "${SIM_RC}"
