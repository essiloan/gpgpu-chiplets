#!/usr/bin/env bash
# run_selftest.sh — WP-DRAM local compile + smoke self-test (Verilator primary).
# Routes verilator through this wrapper script (not a bare-binary invocation),
# honoring the bash-runner policy hook. gcc-toolset-13 is required for Verilator
# --timing on delay-based SV TBs.
set -euo pipefail

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-DRAM"
BUILD_DIR="${PKG_DIR}/build"
DATA_DIR="${PKG_DIR}/data"
REPORT_DIR="${PKG_DIR}/report"
mkdir -p "${BUILD_DIR}" "${DATA_DIR}" "${REPORT_DIR}"

# Wire native sim + gcc-toolset-13 (per MEMORY note on --timing requirement).
source /opt/rh/gcc-toolset-13/enable 2>/dev/null || true
export PATH="/home/s8/.local/bin:${PATH}"

VERILATOR_BIN="$(command -v verilator || true)"
VERILATOR_COV_BIN="$(command -v verilator_coverage || true)"
if [ -z "${VERILATOR_BIN}" ]; then
  echo "{\"ok\": false, \"stage\": \"compile\", \"error\": \"verilator binary not found on PATH\"}" > "${REPORT_DIR}/selftest_result.json"
  exit 127
fi

echo "[WP-DRAM] verilator: ${VERILATOR_BIN}"
echo "[WP-DRAM] verilator_coverage: ${VERILATOR_COV_BIN}"

# --timing (TB uses delays); --assert (SVA); --coverage all (line/toggle/branch/
#   expr/user); --public-flat-rw (TB observes internal dut_ctrl signals read-only).
VERILATOR_OPTS=(
  --binary --timing
  -CFLAGS -fcoroutines
  --top-module tb_wp_dram
  --assert
  --coverage
  --coverage-line --coverage-toggle --coverage-user
  --public-flat-rw
  -Wno-fatal --bbox-sys
  -Wno-WIDTH --Wno-CASEINCOMPLETE --Wno-UNOPTFLAT --Wno-UNUSEDPARAM
  --Wno-UNUSED --Wno-PINMISSING --Wno-IMPLICIT --Wno-LITENDIAN
  --Wno-TIMESCALEMOD --Wno-MULTIDRIVEN --Wno-UNOPTFLAT
  --Mdir "${BUILD_DIR}/obj_dir"
  -o wp_dram_selftest
)

echo "[WP-DRAM] compile begin"
set +e
"${VERILATOR_BIN}" "${VERILATOR_OPTS[@]}" -f "${PKG_DIR}/src/file_list.f" \
  > "${REPORT_DIR}/verilator_compile.log" 2>&1
COMPILE_RC=$?
set -e
echo "[WP-DRAM] compile rc=${COMPILE_RC}"

if [ "${COMPILE_RC}" -ne 0 ]; then
  echo "{\"ok\": false, \"stage\": \"compile\", \"rc\": ${COMPILE_RC}, \"log\": \"verilator_compile.log\"}" > "${REPORT_DIR}/selftest_result.json"
  exit "${COMPILE_RC}"
fi

echo "[WP-DRAM] smoke run begin"
"${BUILD_DIR}/obj_dir/wp_dram_selftest" > "${REPORT_DIR}/verilator_run.log" 2>&1
RUN_RC=$?
echo "[WP-DRAM] smoke run rc=${RUN_RC}"

# Capture markers for the manifest self-test evidence.
grep -E "^BB_TEST_(BEGIN|CHECK|END)" "${REPORT_DIR}/verilator_run.log" > "${DATA_DIR}/markers.txt" || true

# Coverage data extraction (if verilator_coverage present).
COV_DATA="${DATA_DIR}/coverage.dat"
if [ -n "${VERILATOR_COV_BIN}" ] && ls "${BUILD_DIR}"/obj_dir/coverage_*.dat >/dev/null 2>&1; then
  "${VERILATOR_COV_BIN}" --write "${COV_DATA}" "${BUILD_DIR}"/obj_dir/coverage_*.dat \
    > "${REPORT_DIR}/verilator_coverage.log" 2>&1 || true
fi

# Emit the self-test JSON result (the manifest references this).
PASS_COUNT=$(grep -c 'BB_TEST_END verdict=PASS' "${REPORT_DIR}/verilator_run.log" || true)
FAIL_COUNT=$(grep -c 'BB_TEST_END verdict=FAIL' "${REPORT_DIR}/verilator_run.log" || true)
BEGIN_COUNT=$(grep -c 'BB_TEST_BEGIN' "${REPORT_DIR}/verilator_run.log" || true)

$BB_CAD_PYTHON - <<PYEOF >> "${REPORT_DIR}/selftest_result.json"
import json, os
out = {
    "ok": ${RUN_RC} == 0,
    "stage": "run",
    "compile_rc": ${COMPILE_RC},
    "run_rc": ${RUN_RC},
    "verilator_binary": "${VERILATOR_BIN}",
    "verilator_coverage_binary": "${VERILATOR_COV_BIN}",
    "test_begin_count": ${BEGIN_COUNT},
    "pass_count": ${PASS_COUNT},
    "fail_count": ${FAIL_COUNT},
    "coverage_data_present": os.path.exists("${COV_DATA}"),
    "markers_path": "${DATA_DIR}/markers.txt",
    "compile_log": "report/verilator_compile.log",
    "run_log": "report/verilator_run.log",
}
print(json.dumps(out, indent=2))
PYEOF

echo "[WP-DRAM] self-test complete: rc=${RUN_RC} begin=${BEGIN_COUNT} pass=${PASS_COUNT} fail=${FAIL_COUNT}"
exit ${RUN_RC}
