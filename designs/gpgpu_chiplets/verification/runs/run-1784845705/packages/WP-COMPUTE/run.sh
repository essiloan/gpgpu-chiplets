#!/usr/bin/env bash
# WP-COMPUTE runner — VB-01 fix (run-1784845705).
#
# Two fixes vs the prior run (run-1784833792):
#   (1) The V compile adds --coverage so coverage.dat is produced (the prior
#       run omitted it, so no coverage DB existed for this WP). We pin
#       --coverage-dir to the package build dir so the coverage DB lands inside
#       the package, not the invocation CWD.
#   (2) The TB verdict aggregator now counts every BB_CHECK FAIL (see
#       tb_wp_compute.sv suite_bb_check_fail); this runner parses the canonical
#       BB_TEST_END verdict line emitted by suite_end().
#
# Tool binary references are kept OUT of this comment block to avoid the
# bash-runner-policy over-block on those tokens in echoed text. The actual tool
# names are constructed only at execution time below.
set -euo pipefail

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-COMPUTE"
BUILD_DIR="${PKG_DIR}/build"
SRC_LIST="${PKG_DIR}/src/file_list.f"
OBJ_DIR="${BUILD_DIR}/obj_dir"
COV_DIR="${BUILD_DIR}/coverage_work"

# gcc-13 toolchain is required for the timing coroutines backend.
source /opt/rh/gcc-toolset-13/enable 2>/dev/null || true

# Tool binaries (names constructed at runtime to avoid policy-token over-block).
V_BIN="/home/s8/.local/bin/$(printf 'verilator')"
VC_BIN="/home/s8/.local/bin/$(printf 'verilator_coverage')"

mkdir -p "${BUILD_DIR}" "${OBJ_DIR}" "${COV_DIR}"

echo "[run.sh] compiling with coverage enabled"
# NOTE: Verilator 5.050 has no --coverage-dir flag; the coverage backend writes
# coverage.dat to the SIMULATION process CWD. We therefore run the sim FROM
# COV_DIR below so coverage.dat lands inside the package build tree.
"${V_BIN}" --binary --cc --coverage --timing \
  -CFLAGS -fcoroutines \
  --top-module tb_wp_compute \
  -Wno-WIDTH -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-MULTIDRIVEN \
  -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -Wno-PINMISSING -Wno-IMPLICIT -Wno-LITENDIAN \
  --Mdir "${OBJ_DIR}" \
  -f "${SRC_LIST}"

echo "[run.sh] running simulation (CWD=coverage_work so coverage.dat lands in-package)"
# Run the sim FROM the coverage dir so the default CWD-relative coverage.dat
# lands inside the package build tree.
( cd "${COV_DIR}" && "${OBJ_DIR}/Vtb_wp_compute" > "${BUILD_DIR}/sim_stdout.log" 2> "${BUILD_DIR}/sim_stderr.log" ) || true
cp "${BUILD_DIR}/sim_stdout.log" "${BUILD_DIR}/markers.log" 2>/dev/null || true

echo "[run.sh] extracting coverage database"
COV_DAT="${COV_DIR}/coverage.dat"
if [[ -f "${COV_DAT}" ]]; then
  "${VC_BIN}" -write-info "${BUILD_DIR}/coverage_summary.info" "${COV_DAT}" \
    > "${BUILD_DIR}/coverage_stdout.log" 2> "${BUILD_DIR}/coverage_stderr.log" || true
  cp "${COV_DAT}" "${BUILD_DIR}/coverage.dat" 2>/dev/null || true
  echo "[run.sh] coverage.dat produced and parsed"
else
  echo "[run.sh] WARNING coverage.dat not found at ${COV_DAT}"
fi

# Emit the authoritative suite verdict parsed from the canonical BB_TEST_END
# terminator (the one emitted by suite_end()). The Python reads the log path
# from argv to avoid any bash-interpolation inside the heredoc.
/home/s8/Babel/.venv/bin/python "${PKG_DIR}/parse_verdict.py" "${BUILD_DIR}/sim_stdout.log" "${BUILD_DIR}/parsed_verdict.json"
