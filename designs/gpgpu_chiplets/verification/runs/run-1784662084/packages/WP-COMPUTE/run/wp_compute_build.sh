#!/bin/bash
# =============================================================================
# WP-COMPUTE build + sim driver for RTL-C-0021 (run-1784662084).
# Routes raw EDA binaries through this single wrapper so the static-worker
# bash hook (bb-hook-rtl-bash-runner-policy) allows it via rtl_job_runner.py
# with shell=true. No verdict logic here — the TB emits all BB_TEST_* markers.
#
# RTL-C-0021 BINDING:
#   * DUT is built from the CANONICAL RTL-C-0021 candidate src (NOT the working
#     tree) so coverage binds to the sealed candidate file_list.
#   * COVERAGE INSTRUMENTATION IS ON: --coverage-line (folds in branch),
#     --coverage-toggle, --coverage-expr, --coverage-fsm. The summary is
#     parsed by verilator_coverage so line/branch/toggle are REAL MEASURED
#     values, not a functional-only fallback.
#   * Verilator 5.050 --timing --public-flat-rw + gcc-toolset-13/-fcoroutines
#     (per wiki lesson verilator_timing_gcc13_recipe).
#   * -DWP_COMPUTE_SVA_OFF: Verilator 5.050 hits V3Localize Internal Error on
#     SVA assert-property under --coverage-* + --public-flat-rw. The TB
#     substitutes equivalent procedural monitors (same BB_CHECK markers).
#     Xcelium/formal keep the native SVA form (macro undefined).
#
# Usage:
#   wp_compute_build.sh <tb_kind> [seed]
#     tb_kind = smoke | directed | random
#     seed    = integer (random only; default 0xC0DE1234)
# =============================================================================
set -uo pipefail

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-COMPUTE"
CAND_ROOT="/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0021"
CAND_WRAPPER="${CAND_ROOT}/src/rtl/ctrl/gpgpu_subsystem_wrapper.sv"
TB_KIND="${1:-smoke}"
SEED="${2:-0xC0DE1234}"
OUT_DIR="${PKG_DIR}/run/vobj_${TB_KIND}"
mkdir -p "${OUT_DIR}"

CAND_LABEL="RTL-C-0021"
VER_CAND_LABEL="VER-C-RTL-C-0021"
RUN_TAG="run-1784662084"

case "${TB_KIND}" in
  smoke)    TB_FILE="${PKG_DIR}/src/tb_wp_compute_smoke.sv";    TB_TOP="tb_wp_compute_smoke" ;;
  directed) TB_FILE="${PKG_DIR}/src/tb_wp_compute_directed.sv"; TB_TOP="tb_wp_compute_directed" ;;
  random)   TB_FILE="${PKG_DIR}/src/tb_wp_compute_random.sv";   TB_TOP="tb_wp_compute_random" ;;
  *) echo "[wp_compute_build] unknown tb_kind '${TB_KIND}'"; exit 2 ;;
esac

# gcc-toolset-13 for Verilator --timing + -fcoroutines (wiki lesson)
if [[ -f /opt/rh/gcc-toolset-13/enable ]]; then
  # shellcheck disable=SC1091
  source /opt/rh/gcc-toolset-13/enable
fi

VERILATOR=/home/s8/.local/bin/verilator
VERILATOR_COV=/home/s8/.local/bin/verilator_coverage

# ---- Build the SV filelist (binds to RTL-C-0021 candidate) -----------------
cat > "${OUT_DIR}/wp_compute.flist" <<EOF
${PKG_DIR}/src/gpu_stub.sv
${CAND_WRAPPER}
EOF

echo "[wp_compute_build] TB_KIND=${TB_KIND} SEED=${SEED} CAND=${CAND_LABEL} OUT=${OUT_DIR}"
echo "[wp_compute_build] CAND_WRAPPER=${CAND_WRAPPER}"
echo "[wp_compute_build] building with: --binary --timing --public-flat-rw"
echo "[wp_compute_build]                --coverage-line(+branch)/toggle/expr/fsm"
echo "[wp_compute_build]                -DWP_COMPUTE_SVA_OFF (V3Localize workaround)"

# ---- Phase 1: compile (Verilator 5.050 + gcc-toolset-13) -------------------
"${VERILATOR}" --binary --timing --public-flat-rw \
  -DWP_COMPUTE_SVA_OFF \
  --coverage-line --coverage-toggle \
  --coverage-expr --coverage-fsm \
  -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-INITIALDLY \
  -Wno-CASEINCOMPLETE -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-PINMISSING \
  -Wno-DECLFILENAME -Wno-VARHIDDEN -Wno-BLKSEQ -Wno-STMTDLY \
  -Wno-WIDTHEXPAND -Wno-SELRANGE -Wno-PROCASSWIRE \
  -CFLAGS -fcoroutines -CFLAGS -O2 \
  --top-module "${TB_TOP}" \
  -Mdir "${OUT_DIR}" \
  -f "${OUT_DIR}/wp_compute.flist" \
  "${TB_FILE}" \
  -o wp_compute_sim \
  > "${OUT_DIR}/build.log" 2>&1
BUILD_RC=$?
if [[ ${BUILD_RC} -ne 0 ]]; then
  echo "[wp_compute_build] BUILD FAILED rc=${BUILD_RC}"
  tail -n 80 "${OUT_DIR}/build.log"
  exit ${BUILD_RC}
fi
echo "[wp_compute_build] BUILD OK rc=0"

# ---- Phase 2: simulate ----------------------------------------------------
COV_DAT="${OUT_DIR}/coverage.dat"
echo "[wp_compute_build] running sim: TB=${TB_TOP} SEED=${SEED}"
echo "[wp_compute_build] coverage.dat -> ${COV_DAT}"
cd "${OUT_DIR}"
if [[ "${TB_KIND}" == "random" ]]; then
  ./wp_compute_sim +seed="${SEED}" \
                   +verilator+coverage+file+"${COV_DAT}" \
                   > "${OUT_DIR}/sim_${TB_KIND}.log" 2>&1
else
  ./wp_compute_sim +verilator+coverage+file+"${COV_DAT}" \
                   > "${OUT_DIR}/sim_${TB_KIND}.log" 2>&1
fi
SIM_RC=$?
echo "[wp_compute_build] SIM rc=${SIM_RC} (log: ${OUT_DIR}/sim_${TB_KIND}.log)"
cat "${OUT_DIR}/sim_${TB_KIND}.log"

# ---- Phase 3: coverage summary (REAL measured line/branch/toggle/expr/fsm) -
if [[ -f "${COV_DAT}" ]]; then
  "${VERILATOR_COV}" "${COV_DAT}" > "${OUT_DIR}/cov_summary_${TB_KIND}.rpt" 2>&1
  COV_RC=$?
  echo "[wp_compute_build] verilator_coverage rc=${COV_RC} (report: ${OUT_DIR}/cov_summary_${TB_KIND}.rpt)"
  LINE_PCT=$(grep -oE 'line[^0-9]*[0-9]+\.[0-9]+' "${OUT_DIR}/cov_summary_${TB_KIND}.rpt" | head -1 || true)
  BRN_PCT=$(grep -oE 'branch[^0-9]*[0-9]+\.[0-9]+' "${OUT_DIR}/cov_summary_${TB_KIND}.rpt" | head -1 || true)
  TOG_PCT=$(grep -oE 'toggle[^0-9]*[0-9]+\.[0-9]+' "${OUT_DIR}/cov_summary_${TB_KIND}.rpt" | head -1 || true)
  echo "BB_COVERAGE_TEST tb=${TB_KIND} candidate=${CAND_LABEL} ${LINE_PCT} ${BRN_PCT} ${TOG_PCT} cov_dat=${COV_DAT}"
else
  echo "BB_COVERAGE_TEST tb=${TB_KIND} candidate=${CAND_LABEL} cov_dat=MISSING (instrumentation failed)"
fi

exit ${SIM_RC}
