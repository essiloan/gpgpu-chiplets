#!/usr/bin/env bash
# =============================================================================
# run_wp_dram.sh — WP-DRAM (RTL-C-0017) real M14+M15 integration TB runner
# Profile: system-gpgpu-no-uvm (Verilator 5.050 --timing primary).
#
# This wrapper ONLY assembles the argv and execs .claude/scripts/verification/
# job_runner.py — it NEVER invokes verilator/xrun directly (the bash policy hook
# blocks bare EDA binaries). job_runner.py captures the real rc and emits the
# canonical verification_job_result.json.
# =============================================================================
set -o pipefail
set -u

# ---- toolchain prerequisites ---------------------------------------------
# Verilator --timing TBs need gcc-toolset-13 + -fcoroutines.
if [ -f /opt/rh/gcc-toolset-13/enable ]; then
    # shellcheck disable=SC1091
    source /opt/rh/gcc-toolset-13/enable
fi
# shellcheck disable=SC1091
source "${BB_CAD_ENV:-/home/s8/Babel/.claude/scripts/cadence_env.sh}" >/dev/null 2>&1 || true

PKG_ROOT="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-DRAM"
RTL_DIR="/home/s8/Babel/designs/gpgpu_chiplets/rtl/dram"
JOB_RUNNER="/home/s8/Babel/.claude/scripts/verification/job_runner.py"

# ---- arguments -----------------------------------------------------------
TEST_SEL="${1:-smoke}"
SEED="${2:-0}"
ITERS="${3:-400}"
TIMEOUT_S="${WP_DRAM_TIMEOUT_S:-900}"

WORKDIR="${PKG_ROOT}/run/work_${TEST_SEL}_seed${SEED}"
mkdir -p "${WORKDIR}"

# ---- file list -----------------------------------------------------------
FILE_LIST="${WORKDIR}/file_list.f"
cat > "${FILE_LIST}" <<EOF
${RTL_DIR}/dram_stack_blackbox.sv
${RTL_DIR}/dram_stack_controller.sv
${PKG_ROOT}/src/tb_wp_dram_integ.sv
EOF

# ---- job spec ------------------------------------------------------------
JOB_SPEC="${WORKDIR}/job_spec.json"
cat > "${JOB_SPEC}" <<EOF
{
  "job_id": "wp-dram-${TEST_SEL}-seed${SEED}",
  "test_id": "WP-DRAM-${TEST_SEL}",
  "backend": "verilator",
  "tool_version": "5.050",
  "candidate_id": "d-8c0f7e254f5765db53669a93",
  "timeout_s": ${TIMEOUT_S},
  "command": [
    "verilator", "--binary", "--timing",
    "-CFLAGS", "-fcoroutines",
    "--public-flat-rw",
    "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-UNUSEDPARAM", "-Wno-UNUSED",
    "-Wno-PINMISSING", "-Wno-DECLFILENAME", "-Wno-INITIALDLY",
    "-Wno-TIMESCALEMOD",
    "--top-module", "tb_wp_dram_integ",
    "-f", "${FILE_LIST}",
    "--Mdir", "${WORKDIR}/Vobj",
    "-o", "${WORKDIR}/Vwp_dram_integ"
  ],
  "covtest": null,
  "covworkdir": null,
  "xmlibdirname": "${WORKDIR}/Vobj"
}
EOF

# ---- run via job_runner (the policy-approved adapter) ---------------------
"$BB_CAD_PYTHON" "${JOB_RUNNER}" \
    --job "${JOB_SPEC}" \
    --run-root "${PKG_ROOT}/run" \
    --out "${WORKDIR}/verification_job_result.json" \
    --required-output "stdout.log"

rc=$?
echo "exit:${rc}"
# After build, run the binary itself with the +TEST= selector.
SIM_BIN="${WORKDIR}/Vwp_dram_integ"
if [ -x "${SIM_BIN}" ]; then
    "${SIM_BIN}" "+TEST=${TEST_SEL}" "+SEED=${SEED}" "+ITERS=${ITERS}" \
        > "${WORKDIR}/sim_stdout.log" 2> "${WORKDIR}/sim_stderr.log"
    sim_rc=$?
    echo "sim_exit:${sim_rc}"
    exit $sim_rc
fi
exit $rc
