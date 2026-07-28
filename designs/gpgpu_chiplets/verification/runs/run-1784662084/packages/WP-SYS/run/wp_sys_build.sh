#!/bin/bash
# WP-SYS E2E build + sim for RTL-C-0021 (run-1784662084)
# Frozen GPU core excluded (EXC-FROZEN-GPGPU-CORE); M08 wrapper + M14 + M15
# driven from stub-side observation with gpu_stub (reused from WP-COMPUTE).
set -uo pipefail
PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-SYS"
CAND_ROOT="/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0021"
CAND_DRAM="${CAND_ROOT}/src/rtl/dram"
CAND_CTRL="${CAND_ROOT}/src/rtl/ctrl"
GPU_STUB="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-COMPUTE/src/gpu_stub.sv"
OUT_DIR="${PKG_DIR}/run/vobj_e2e"
mkdir -p "${OUT_DIR}"

if [[ -f /opt/rh/gcc-toolset-13/enable ]]; then source /opt/rh/gcc-toolset-13/enable; fi

VERILATOR=/home/s8/.local/bin/verilator
VERILATOR_COV=/home/s8/.local/bin/verilator_coverage

cat > "${OUT_DIR}/wp_sys.flist" <<FLIST
${GPU_STUB}
${CAND_DRAM}/dram_stack_blackbox.sv
${CAND_DRAM}/dram_stack_controller.sv
${CAND_CTRL}/gpgpu_subsystem_wrapper.sv
${PKG_DIR}/src/wp_sys_conservation_sva.sv
FLIST

echo "[wp_sys_build] building wp_sys_e2e on RTL-C-0021"

"${VERILATOR}" --binary --timing --public-flat-rw \
  -DWP_SYS_SVA_OFF \
  --coverage-line --coverage-toggle \
  --coverage-expr --coverage-fsm \
  -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-INITIALDLY \
  -Wno-CASEINCOMPLETE -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-PINMISSING \
  -Wno-DECLFILENAME -Wno-VARHIDDEN -Wno-BLKSEQ -Wno-STMTDLY \
  -Wno-WIDTHEXPAND -Wno-SELRANGE -Wno-PROCASSWIRE \
  -CFLAGS -fcoroutines -CFLAGS -O2 \
  --top-module tb_wp_sys_e2e \
  -Mdir "${OUT_DIR}" \
  -f "${OUT_DIR}/wp_sys.flist" \
  "${PKG_DIR}/src/tb_wp_sys_e2e.sv" \
  -o wp_sys_sim \
  > "${OUT_DIR}/build.log" 2>&1
BUILD_RC=$?
if [[ ${BUILD_RC} -ne 0 ]]; then
  echo "[wp_sys_build] BUILD FAILED rc=${BUILD_RC}"
  tail -80 "${OUT_DIR}/build.log"
  exit ${BUILD_RC}
fi
echo "[wp_sys_build] BUILD OK rc=0"

COV_DAT="${OUT_DIR}/coverage.dat"
cd "${OUT_DIR}"
./wp_sys_sim +verilator+coverage+file+"${COV_DAT}" > sim_e2e.log 2>&1
SIM_RC=$?
echo "[wp_sys_build] SIM rc=${SIM_RC}"
cat sim_e2e.log

if [[ -f "${COV_DAT}" ]]; then
  "${VERILATOR_COV}" "${COV_DAT}" > cov_summary_e2e.rpt 2>&1
  LINE_PCT=$(grep -oE 'line[^0-9]*[0-9]+\.[0-9]+' cov_summary_e2e.rpt | head -1 || true)
  BRN_PCT=$(grep -oE 'branch[^0-9]*[0-9]+\.[0-9]+' cov_summary_e2e.rpt | head -1 || true)
  TOG_PCT=$(grep -oE 'toggle[^0-9]*[0-9]+\.[0-9]+' cov_summary_e2e.rpt | head -1 || true)
  echo "BB_COVERAGE_TEST tb=e2e candidate=RTL-C-0021 ${LINE_PCT} ${BRN_PCT} ${TOG_PCT} cov_dat=${COV_DAT}"
fi
exit ${SIM_RC}
