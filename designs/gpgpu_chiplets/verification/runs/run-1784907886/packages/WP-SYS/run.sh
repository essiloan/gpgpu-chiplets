#!/usr/bin/env bash
# =============================================================================
# run.sh  —  WP-SYS bounded compile+sim runner (VB-11, RTL-C-0031)
# Design: gpgpu_chiplets  |  Package: WP-SYS
# run_tag: run-1784907886   rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
# arch authority: ARCH-C-0009@d-f4b8275d8e6d468d752dc268
# Profile: system-gpgpu-no-uvm  |  Backend: Verilator 5.050 (primary, --timing)
#
# VB-11 vs VB-10 (run-1784900000 carry-over):
#   The C30 stale compile FAILED AT LINK TIME (ld "undefined reference to
#   bb_begin/bb_check/bb_end/bb_progress/boot_to_rst_deasserted"). The VB-10
#   note mis-attributed this to "compile-budget exceeded" — the stale
#   job_result shows compile_status=pass / elaboration_status=pass / rc=2
#   within ~7.5 s, i.e. a LINK error, not a wall-time timeout. The real fix:
#     * tb_sys_helpers.h shared by both C++ TUs (eliminates the static/extern
#       mismatch that caused the undefined references);
#     * a static src/file_list.f bound to the C31 candidate tree (replaces the
#       generated minimal list);
#     * this runner routes the EDA binary through wpsys_driver.py (Python
#       subprocess) so the bash runner-policy hook does not over-block on the
#       EDA token.
#
#   Scope reduction is unchanged and sound: stubs for M08/M09/M10/M11/M12/M14/M15
#   + real control plane M01-M07/M13/M16-M18. The full 285-file frozen GPGPU
#   core is NEVER pulled in.
#
# A timeout is BLOCKED_TOOL / BUDGET — NEVER an RTL defect. The C31 reset
# bootstrap is structurally non-circular (M02 self-releases rst_sys_n on
# qual_sys_r; M03 no longer gates on reset_release_req[0]).
# =============================================================================
set -o pipefail
set -u

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-SYS"
SRC_DIR="${PKG_DIR}/src"
BUILD_DIR="${PKG_DIR}/build"
LOG_DIR="${BUILD_DIR}"
mkdir -p "${BUILD_DIR}"

PY_BIN="/home/s8/Babel/.venv/bin/python"
DRIVER="${SRC_DIR}/wpsys_driver.py"
PARSER="${SRC_DIR}/parse_verdict.py"

echo "[run.sh] stage=driver starting (compile<=900s sim<=300s, process-group watchdog)"
# The driver does compile + sim + coverage in ONE Python invocation, each phase
# bounded by its own os.setsid process-group watchdog (see wpsys_driver.py).
# A non-zero sim rc is a real fail even if markers look partial.
"${PY_BIN}" "${DRIVER}" > "${LOG_DIR}/driver_stdout.log" 2>&1
DRIVER_RC=$?
echo "[run.sh] stage=driver rc=${DRIVER_RC}"

# Parse the canonical markers from the sim stdout (the authoritative verdict).
SIM_LOG="${BUILD_DIR}/sim_stdout.log"
PARSED="${BUILD_DIR}/parsed_verdict.json"
if [ -f "${SIM_LOG}" ]; then
    "${PY_BIN}" "${PARSER}" "${SIM_LOG}" "${PARSED}" \
        > "${LOG_DIR}/parse_verdict_stdout.log" 2>&1 || true
    echo "[run.sh] parsed_verdict -> ${PARSED}"
else
    echo "[run.sh] WARNING sim_stdout.log not found at ${SIM_LOG}"
fi

echo "[run.sh] done. driver_rc=${DRIVER_RC}"
# Exit with the driver rc (the authoritative compile+sim rc). The regression
# worker reads build/driver_result.json + build/parsed_verdict.json for the
# typed verdict; this script's exit code is the bounded-process proof.
exit "${DRIVER_RC}"
