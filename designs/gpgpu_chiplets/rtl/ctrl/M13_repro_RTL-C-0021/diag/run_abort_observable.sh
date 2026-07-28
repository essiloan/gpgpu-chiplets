#!/usr/bin/env bash
# run_abort_observable.sh -- dynamically confirm M5 IS OBSERVABLE on the
# abort-recovery path (CLEAN drops the post-abort txn at the mailbox layer;
# M5 mutant passes it through).
set -u
source /home/s8/Babel/.claude/scripts/cadence_env.sh >/dev/null 2>&1 || true
[ -f /opt/rh/gcc-toolset-13/enable ] && source /opt/rh/gcc-toolset-13/enable

VERILATOR=/home/s8/.local/bin/verilator
TB_DIR=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021
RESULTS=${TB_DIR}/diag/abort_observable_results.txt
: > "${RESULTS}"

run_one () {
  local label="$1"; local dut="$2"; local workdir="$3"
  mkdir -p "${workdir}"; cd "${workdir}"
  if [ -d obj_dir ]; then mv obj_dir "obj_dir.stale.$(date +%s%N)"; fi
  local vlog=$("${VERILATOR}" --binary --timing -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT \
      -CFLAGS -fcoroutines --top-module tb_m13_abort_observable "${dut}" "${TB_DIR}/diag/tb_m13_abort_observable.sv" 2>&1)
  local brc=$?
  if [ "${brc}" != "0" ]; then
    echo "RUN ${label}: BUILD_FAIL rc=${brc}" | tee -a "${RESULTS}"
    return
  fi
  local slog=$(./obj_dir/Vtb_m13_abort_observable 2>&1)
  local verdict="UNKNOWN"
  if echo "${slog}" | grep -q '^BB_TEST_END tb_m13_abort_observable PASS'; then verdict="PASS";
  elif echo "${slog}" | grep -q '^BB_TEST_END tb_m13_abort_observable FAIL'; then verdict="FAIL"; fi
  echo "==================== ${label} ====================" | tee -a "${RESULTS}"
  echo "${slog}" | grep -E '^(BB_CHECK|BB_TEST_END)' | tee -a "${RESULTS}"
  echo "RUN ${label}: ${verdict}" | tee -a "${RESULTS}"
}

# Clean DUT -- expect PASS with S3_clean_drop_* checks (verifying the DUT defect)
run_one "CLEAN" "${TB_DIR}/../hipi_ctrl_cdc_bridge.sv" "${TB_DIR}/diag/work_abort_clean"

# M5 mutant -- expect PASS with S3_m5_passthrough_* checks (verifying observability)
run_one "M5_MUTANT" "${TB_DIR}/diag/mut_dut/M5_overwrite_outstanding.sv" "${TB_DIR}/diag/work_abort_m5"

echo "==================== SUMMARY ====================" | tee -a "${RESULTS}"
cat "${RESULTS}"
