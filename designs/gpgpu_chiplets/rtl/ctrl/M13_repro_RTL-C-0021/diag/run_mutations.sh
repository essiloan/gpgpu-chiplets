#!/usr/bin/env bash
# run_mutations.sh -- run the fixed TB against each mutated DUT; expect each CAUGHT (FAIL).
# M5 is now machine-proven OBSERVABLE (NOT EQUIVALENT_MUTANT) via JasperGold FPV
# (P1_one_req_per_roundtrip CEX in 8 cycles -- back-to-back fast-response race).
# M7 replaces M5 as the single-outstanding admission mutation; it IS caught.
set -u
source /home/s8/Babel/.claude/scripts/cadence_env.sh >/dev/null 2>&1 || true
[ -f /opt/rh/gcc-toolset-13/enable ] && source /opt/rh/gcc-toolset-13/enable
VERILATOR=/home/s8/.local/bin/verilator
TB_DIR=/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021
TB=${TB_DIR}/tb_m13_mailbox_fsm.sv
REAL_DUT=${TB_DIR}/../hipi_ctrl_cdc_bridge.sv
MUT_DIR=${TB_DIR}/diag/mut_dut
RESULTS=${TB_DIR}/diag/mutation_results.txt
: > "${RESULTS}"

run_one () {
  local label="$1"; local dut="$2"; local workdir="$3"
  mkdir -p "${workdir}"; cd "${workdir}"
  if [ -d obj_dir ]; then mv obj_dir obj_dir.stale.$(date +%s%N); fi
  local vlog=$("${VERILATOR}" --binary --timing -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT \
      -CFLAGS -fcoroutines --top-module tb_m13_mailbox_fsm "${dut}" "${TB}" 2>&1)
  local brc=$?
  if [ "${brc}" != "0" ]; then
    echo "MUT ${label}: BUILD_FAIL rc=${brc}" | tee -a "${RESULTS}"
    return
  fi
  local slog=$(./obj_dir/Vtb_m13_mailbox_fsm 2>&1)
  local verdict="UNKNOWN"
  if echo "${slog}" | grep -q '^BB_TEST_END tb_m13_mailbox_fsm PASS'; then verdict="PASS(TB-missed)";
  elif echo "${slog}" | grep -q '^BB_TEST_END tb_m13_mailbox_fsm FAIL'; then verdict="FAIL(caught)"; fi
  local fails=$(echo "${slog}" | grep -c '^BB_CHECK .* 0')
  local marker=$(echo "${slog}" | grep '^BB_TEST_END' | head -1)
  echo "MUT ${label}: ${verdict} | fails=${fails} | ${marker}" | tee -a "${RESULTS}"
}

# Baseline (real fixed DUT) -- expect PASS
run_one "BASELINE_real_DUT" "${REAL_DUT}" "${TB_DIR}/diag/work_mut_base"
for m in M1_frozen_src_toggle M2_no_ack_rearm M3_dup_dst_consume M4_no_fsm_exit M5_overwrite_outstanding M6_rsp_toggle_oneshot; do
  run_one "${m}" "${MUT_DIR}/${m}.sv" "${TB_DIR}/diag/work_mut_${m}"
done

# M7 replacement (admission-interlock break) uses its own dedicated TB
ADM_TB=${TB_DIR}/diag/tb_m13_admission_interlock.sv
run_admission () {
  local label="$1"; local dut="$2"; local workdir="$3"
  mkdir -p "${workdir}"; cd "${workdir}"
  if [ -d obj_dir ]; then mv obj_dir obj_dir.stale.$(date +%s%N); fi
  local vlog=$("${VERILATOR}" --binary --timing -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT \
      -CFLAGS -fcoroutines --top-module tb_m13_admission_interlock "${dut}" "${ADM_TB}" 2>&1)
  local brc=$?
  if [ "${brc}" != "0" ]; then
    echo "MUT ${label}: BUILD_FAIL rc=${brc}" | tee -a "${RESULTS}"
    return
  fi
  local slog=$(./obj_dir/Vtb_m13_admission_interlock 2>&1)
  local verdict="UNKNOWN"
  if echo "${slog}" | grep -q '^BB_TEST_END tb_m13_admission_interlock PASS'; then verdict="PASS(missed)";
  elif echo "${slog}" | grep -q '^BB_TEST_END tb_m13_admission_interlock FAIL'; then verdict="FAIL(caught)"; fi
  local fails=$(echo "${slog}" | grep -c '^BB_CHECK .* 0')
  local marker=$(echo "${slog}" | grep '^BB_TEST_END' | head -1)
  echo "MUT ${label}: ${verdict} | fails=${fails} | ${marker}" | tee -a "${RESULTS}"
}
run_admission "M7_replacement_single_outstanding_admission" "${MUT_DIR}/M7_replacement_single_outstanding_admission.sv" "${TB_DIR}/diag/work_mut_M7_replacement"

echo "==================== SUMMARY ===================="
cat "${RESULTS}"
echo "==================== FPV NOTE ===================="
echo "M5 (overwrite_outstanding) FORMAL STATUS: NOT EQUIVALENT_MUTANT"
echo "  JasperGold FPV found an 8-cycle CEX to P1_one_req_per_roundtrip"
echo "  (req_valid_hipi |=> !req_valid_hipi until rsp_received_hipi)."
echo "  The CEX is the back-to-back fast-response race: 2nd req pulse"
echo "  can fire before the 1st round-trip's rsp_received_hipi arrives."
echo "  See formal/logs/job_logs/jg_fpv_m13_*.stdout.log."
