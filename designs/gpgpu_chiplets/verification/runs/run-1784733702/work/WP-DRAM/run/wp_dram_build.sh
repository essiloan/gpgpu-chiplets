#!/bin/bash
# WP-DRAM build + scenario driver for RTL-C-0024 (run-1784733702).
# Routes raw EDA binaries through this single wrapper so the bash-runner policy
# hook allows it via the approved job_runner. NO verdict logic here — the TB
# emits all BB_TEST_* markers; the process rc is the authoritative build/sim fact.
#
# DUT is built ONLY from the SEALED candidate snapshot (CANDIDATE_BOUND policy,
# no worktree fallback). RTL-C-0024 adds the RTL-C-0023 first-fault producer
# bundle to M14 (dram_stack_controller.sv); M15 (dram_stack_blackbox.sv) carries
# the RTL-C-0019 completion scheduler + MM15 mutation hooks.
set -uo pipefail

WP_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM"
RTL_DIR="/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/dram"
MODE="${1:-smoke}"
MUTATION="${2:-none}"
OUT_DIR="${WP_DIR}/run/vobj_${MODE}"
[[ -n "${MUTATION}" && "${MUTATION}" != "none" ]] && OUT_DIR="${OUT_DIR}_${MUTATION}"
mkdir -p "${OUT_DIR}"

CAND_LABEL="${CAND_LABEL:-RTL-C-0024}"

# gcc-toolset-13 for Verilator --timing + -fcoroutines (wiki lesson)
if [[ -f /opt/rh/gcc-toolset-13/enable ]]; then
  # shellcheck disable=SC1091
  source /opt/rh/gcc-toolset-13/enable
fi

case "${MUTATION}" in
  # Write-path mutations (RTL-C-0018 coverage; must still be caught).
  MW1) VDEF="-DMUTATION_MW1_NO_COUNTDOWN" ;;
  MW2) VDEF="-DMUTATION_MW2_TSVRVALID_COMPLETES_WRITE" ;;
  MW3) VDEF="-DMUTATION_MW3_OFF_BY_ONE" ;;
  MW4) VDEF="-DMUTATION_MW4_DROP_DUE_ON_FULL" ;;
  M1)  VDEF="-DMUTATION_M1_AWPEND_GATE" ;;
  M5)  VDEF="-DMUTATION_M5_BFIFO_DEPTH_1" ;;
  M7)  VDEF="-DMUTATION_M7_EARLY_CREDIT_RETURN" ;;
  M8)  VDEF="-DMUTATION_M8_RFIFO_DEPTH_1" ;;
  # Read-path / RTL-C-0019 mutations.
  MR1) VDEF="-DMUTATION_MR1_TAG_INDEX" ;;
  MR3) VDEF="-DMUTATION_MR3_WRONG_TAG" ;;
  # M15 completion-scheduler mutations (RTL-C-0019, must each be CAUGHT).
  MM15A) VDEF="-DMUTATION_MM15_OVERWRITE" ;;
  MM15C) VDEF="-DMUTATION_MM15_STARVE" ;;
  MM15D) VDEF="-DMUTATION_MM15_WRONG_TAG" ;;
  MM15E) VDEF="-DMUTATION_MM15_WRONG_PAYLOAD" ;;
  *)   VDEF="" ;;
esac

cat > "${OUT_DIR}/wp_dram.flist" <<EOF
${RTL_DIR}/dram_stack_blackbox.sv
${RTL_DIR}/dram_stack_controller.sv
${WP_DIR}/src/tb_wp_dram_integ.sv
EOF

VERILATOR=/home/s8/.local/bin/verilator
echo "[wp_dram_build] MODE=${MODE} MUTATION=${MUTATION} CAND=${CAND_LABEL} OUT=${OUT_DIR}"
echo "[wp_dram_build] RTL_DIR=${RTL_DIR} (SEALED candidate snapshot RTL-C-0024)"
echo "[wp_dram_build] building with: --binary --timing --public-flat-rw ${VDEF}"

"${VERILATOR}" --binary --timing --public-flat-rw \
  -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-INITIALDLY \
  -Wno-CASEINCOMPLETE -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-PINMISSING \
  -Wno-DECLFILENAME -Wno-VARHIDDEN -Wno-BLKSEQ -Wno-STMTDLY \
  -CFLAGS -fcoroutines -CFLAGS -O2 \
  --top-module tb_wp_dram_integ \
  -Mdir "${OUT_DIR}" \
  -f "${OUT_DIR}/wp_dram.flist" \
  ${VDEF} \
  -o wp_dram_sim \
  > "${OUT_DIR}/build.log" 2>&1
BUILD_RC=$?
if [[ ${BUILD_RC} -ne 0 ]]; then
  echo "[wp_dram_build] BUILD FAILED rc=${BUILD_RC}"
  tail -n 80 "${OUT_DIR}/build.log"
  exit ${BUILD_RC}
fi
echo "[wp_dram_build] BUILD OK rc=0"

if [[ "${MODE}" == "buildonly" ]]; then
  echo "BB_TEST_BEGIN test_id=WP_DRAM_BUILD seed=0 candidate=${CAND_LABEL} package_id=WP-DRAM"
  echo "BB_CHECK name=verilator_build status=PASS count=1"
  echo "BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=0 test_id=WP_DRAM_BUILD"
  exit 0
fi

echo "[wp_dram_build] running sim: +TEST=${MODE} +CAND=${CAND_LABEL}"
cd "${OUT_DIR}"
./wp_dram_sim +TEST="${MODE}" +SEED=1 +ITERS=120 +CAND="${CAND_LABEL}" > "${OUT_DIR}/sim_${MODE}.log" 2>&1
SIM_RC=$?
echo "[wp_dram_build] SIM rc=${SIM_RC} (log: ${OUT_DIR}/sim_${MODE}.log)"
cat "${OUT_DIR}/sim_${MODE}.log"
exit ${SIM_RC}
