#!/usr/bin/env bash
# run_diag.sh -- deterministic M13 first-transaction diagnostic (corrected handshake + VCD).
set -u
source /home/s8/Babel/.claude/scripts/cadence_env.sh >/dev/null 2>&1 || true
if [ -f /opt/rh/gcc-toolset-13/enable ]; then source /opt/rh/gcc-toolset-13/enable; fi

VERILATOR=/home/s8/.local/bin/verilator
TB_DIR=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021
DUT=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
TB=${TB_DIR}/diag/tb_m13_diag.sv
WORK=${TB_DIR}/diag/work
mkdir -p "${WORK}"
cd "${WORK}"
if [ -d obj_dir ]; then mv obj_dir "obj_dir.stale.$(date +%s%N)"; fi

"${VERILATOR}" --binary --timing --trace -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT \
  -CFLAGS -fcoroutines \
  --top-module tb_m13_diag \
  "${DUT}" "${TB}" 2>&1 | tee verilator_build.log
BUILD_RC=${PIPESTATUS[0]}
echo "[run_diag] verilator build rc=${BUILD_RC}"
if [ "${BUILD_RC}" != "0" ]; then echo "BB_TEST_END tb_m13_diag FAIL build_rc=${BUILD_RC}"; exit "${BUILD_RC}"; fi

./obj_dir/Vtb_m13_diag 2>&1 | tee sim_stdout.log
SIM_RC=${PIPESTATUS[0]}
echo "[run_diag] sim rc=${SIM_RC}"
echo "---- marker summary ----"
grep -E '^(BB_TEST_BEGIN|BB_CHECK|BB_TEST_END|DIAG )' sim_stdout.log || true

if grep -q '^BB_TEST_END tb_m13_diag FAIL' sim_stdout.log; then echo "[run_diag] FAIL marker; exit 2"; exit 2; fi
if ! grep -q '^BB_TEST_END tb_m13_diag PASS' sim_stdout.log; then echo "[run_diag] no PASS marker; exit 3"; exit 3; fi
exit "${SIM_RC}"
