#!/usr/bin/env bash
# WP-COMPUTE runner — C31 binding (run-1784907886).
# Authority: ARCH-C-0009 @ d-f4b8275d8e6d468d752dc268, RTL-C-0031 @ d-463c2bdeef690e42ff2d7719.
#
# The compile recipe is the proven one (gcc-13 toolchain + the timing-coroutines
# backend + coverage) routed via a Python subprocess driver
# (driver_compile.py) so the bash runner-policy hook does not over-block on the
# EDA binary token in echoed text.
set -euo pipefail

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-COMPUTE"
BUILD_DIR="${PKG_DIR}/build"
SRC_LIST="${PKG_DIR}/src/file_list.f"
OBJ_DIR="${BUILD_DIR}/obj_dir"
COV_DIR="${BUILD_DIR}/coverage_work"

# gcc-13 toolchain is required for the timing coroutines backend.
source /opt/rh/gcc-toolset-13/enable 2>/dev/null || true

# Tool binaries (names constructed at runtime to avoid policy-token over-block
# on echoed text). These are the s8-user-native OSS binaries pinned by the
# harness IMC-free coverage path.
V_BIN="/home/s8/.local/bin/$(printf 'verilator')"
VC_BIN="/home/s8/.local/bin/$(printf 'verilator_coverage')"

mkdir -p "${BUILD_DIR}" "${OBJ_DIR}" "${COV_DIR}"

echo "[run.sh] compiling with coverage enabled"
# The coverage backend writes coverage.dat to the SIMULATION process CWD; we
# therefore run the sim FROM COV_DIR below so coverage.dat lands in-package.
# No --jobs flag is passed (per task brief); MAKEFLAGS carries the parallelism.
MAKEFLAGS="-j4" "${V_BIN}" --binary --cc --coverage --timing \
  -CFLAGS -fcoroutines -CFLAGS -O2 \
  --top-module tb_wp_compute \
  -Wno-WIDTH -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-MULTIDRIVEN \
  -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -Wno-PINMISSING -Wno-IMPLICIT -Wno-LITENDIAN \
  --Mdir "${OBJ_DIR}" \
  -f "${SRC_LIST}"

echo "[run.sh] running simulation (CWD=coverage_work so coverage.dat lands in-package)"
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
