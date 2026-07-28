#!/bin/bash
# Negative-control: each mutation rebuilds the DUT with a -D fault and runs its
# oracle scenario. A mutation is CAUGHT iff the scenario's BB_TEST_END verdict is
# FAIL (the checker fired). A mutation that PASSES = a blind checker (bad).
# Build+sim both routed through wp_dram_build.sh under job_runner.
set -uo pipefail
WP="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM"
BUILD="${WP}/run/wp_dram_build.sh"
PY="/home/s8/Babel/.venv/bin/python"
RUNNER="/home/s8/Babel/.claude/scripts/verification/job_runner.py"
OUT="${WP}/evidence/mutation_results.jsonl"
LOGD="${WP}/log/mut_logs"
mkdir -p "${LOGD}"
: > "${OUT}"

# mutation -> oracle scenario (the test whose checker must catch it)
declare -A ORACLE=(
  [M1]="S14"      [M5]="S14"     [M8]="S15"
  [MW1]="S14_LAT" [MW3]="S14_LAT"
  [MR1]="S18"     [MR3]="S17"
  [MM15A]="S22"   [MM15C]="S22"  [MM15D]="S17"  [MM15E]="S17"
)

for M in M1 M5 M8 MW1 MW3 MR1 MR3 MM15A MM15C MM15D MM15E; do
  T="${ORACLE[$M]}"
  JOB="${WP}/run/job_mut_${M}.json"
  cat > "${JOB}" <<EOF
{
  "job_id": "wpdram-rtlc0024-mut-${M}",
  "test_id": "WP_DRAM_MUT_${M}_${T}",
  "backend": "verilator",
  "candidate_id": "RTL-C-0024",
  "timeout_s": 1200,
  "command": ["bash", "${BUILD}", "${T}", "${M}"]
}
EOF
  RES="${WP}/run/result_mut_${M}.json"
  LOG="${LOGD}/mut_${M}.log"
  setsid --wait timeout 1300 "${PY}" "${RUNNER}" \
    --job "${JOB}" --run-root "${WP}/run" --out "${RES}" > "${LOG}" 2>&1
  RC=$?
  # The wrapper prints the sim log to its own stdout, captured by job_runner
  # into the workdir stdout.log. Find it.
  WD=$(${PY} -c "import json;print(json.load(open('${RES}')).get('workdir',''))" 2>/dev/null)
  SO="${WD}/stdout.log"
  VERDICT=$(grep -h "BB_TEST_END" "${SO}" 2>/dev/null | grep -oE "verdict=[a-z]+" | tail -1 | cut -d= -f2)
  FAILS=$(grep -hc "status=FAIL" "${SO}" 2>/dev/null)
  PROC=$(${PY} -c "import json;print(json.load(open('${RES}'))['process_return_code'])" 2>/dev/null)
  # CAUGHT = verdict fail OR >=1 FAIL check (build failure also counts as caught-by-compile).
  CAUGHT="no"
  [[ "${VERDICT}" == "fail" || "${FAILS}" -ge 1 ]] && CAUGHT="yes"
  echo "{\"mutation\":\"${M}\",\"oracle\":\"${T}\",\"proc_rc\":\"${PROC}\",\"verdict\":\"${VERDICT}\",\"fail_checks\":${FAILS},\"caught\":\"${CAUGHT}\"}" >> "${OUT}"
  echo "[mut] ${M} oracle=${T}: verdict=${VERDICT} fails=${FAILS} caught=${CAUGHT}"
done
ORPH=$(pgrep -f "wp_dram_sim" | wc -l)
echo "[mut] orphan_count(wp_dram_sim)=${ORPH}"
echo "[mut] done -> ${OUT}"
