#!/usr/bin/env bash
# M13 directed regression against SEALED RTL-C-0026 hipi_ctrl_cdc_bridge bytes.
# Mirror of M13_repro_RTL-C-0021/run_directed.sh but DUT = sealed candidate bytes.
set -u
if [ -f /opt/rh/gcc-toolset-13/enable ]; then source /opt/rh/gcc-toolset-13/enable; fi
VERILATOR=/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator
DUT=/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0026/src/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
TB=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/tb_m13_mailbox_fsm.sv
WORK=/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/m13/work
mkdir -p "${WORK}"; cd "${WORK}"
echo "[m13] DUT=${DUT}"; echo "[m13] DUT_sha=$(sha256sum "${DUT}" | awk '{print $1}')"
if [ -d obj_dir ]; then mv obj_dir "obj_dir.stale.$(date +%s%N)"; fi
"${VERILATOR}" --binary --timing --assert -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT \
  -CFLAGS -fcoroutines --top-module tb_m13_mailbox_fsm \
  "${DUT}" "${TB}" 2>&1 | tee "${WORK}/verilator_build.log"
BUILD_RC=${PIPESTATUS[0]}
echo "[m13] build rc=${BUILD_RC}"
if [ "${BUILD_RC}" != "0" ]; then echo "BB_TEST_END tb_m13_mailbox_fsm FAIL build_rc=${BUILD_RC}"; exit "${BUILD_RC}"; fi
if [ ! -x "./obj_dir/Vtb_m13_mailbox_fsm" ]; then echo "BB_TEST_END tb_m13_mailbox_fsm FAIL no_binary"; exit 2; fi
./obj_dir/Vtb_m13_mailbox_fsm 2>&1 | tee "${WORK}/sim_stdout.log"
SIM_RC=${PIPESTATUS[0]}
echo "[m13] sim rc=${SIM_RC}"
grep -E '^BB_(TEST_BEGIN|CHECK|TEST_END)' "${WORK}/sim_stdout.log" || true
if grep -q '^BB_TEST_END tb_m13_mailbox_fsm FAIL' "${WORK}/sim_stdout.log"; then exit 2; fi
if ! grep -q '^BB_TEST_END tb_m13_mailbox_fsm PASS' "${WORK}/sim_stdout.log"; then exit 3; fi
exit "${SIM_RC}"
