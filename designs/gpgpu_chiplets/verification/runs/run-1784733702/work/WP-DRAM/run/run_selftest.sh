#!/bin/bash
# Self-test driver. The DUT+TB binary is MODE-INDEPENDENT (scenario chosen via
# +TEST= plusarg), so we build ONCE via the approved job_runner (buildonly,
# already done) and then run the SAME sealed binary per scenario. Each sim run
# is its own job_runner invocation (process-fact truth, unique workdir, finite
# timeout, setsid --wait for full process-tree reaping -> orphan_count 0).
# NO verdict logic here; the TB emits all BB_TEST_* markers.
set -uo pipefail
WP="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-DRAM"
SIM="${WP}/run/vobj_buildonly/wp_dram_sim"
PY="/home/s8/Babel/.venv/bin/python"
RUNNER="/home/s8/Babel/.claude/scripts/verification/job_runner.py"
OUT="${WP}/evidence/selftest_results.jsonl"
LOGD="${WP}/log/job_logs"
mkdir -p "${LOGD}"
: > "${OUT}"

if [[ ! -x "${SIM}" ]]; then
  echo "[selftest] FATAL: sealed sim binary missing (${SIM}); run buildonly first"
  exit 2
fi

# CLEAN run must be all-pass. Representative regression set covering each known
# DRAM defect family + all FF (S24..S30) additions.
TESTS="smoke S14 S14_LAT S15 S17 S18 S19 S20 S22 S23 S24 S25 S26 S27 S28 S29 S30"

for T in ${TESTS}; do
  SIMLOG="${LOGD}/sim_${T}.log"
  JOB="${WP}/run/job_${T}.json"
  cat > "${JOB}" <<EOF
{
  "job_id": "wpdram-rtlc0024-${T}",
  "test_id": "WP_DRAM_${T}",
  "backend": "verilator",
  "candidate_id": "RTL-C-0024",
  "timeout_s": 900,
  "command": ["${SIM}", "+TEST=${T}", "+SEED=1", "+ITERS=120", "+CAND=RTL-C-0024"]
}
EOF
  RES="${WP}/run/result_${T}.json"
  setsid --wait timeout 950 "${PY}" "${RUNNER}" \
    --job "${JOB}" --run-root "${WP}/run" --out "${RES}" > "${SIMLOG}" 2>&1
  RC=$?
  VERDICT=$(grep -h "BB_TEST_END" "${SIMLOG}" 2>/dev/null | grep -oE "verdict=[a-z]+" | head -1 | cut -d= -f2)
  FAILS=$(grep -hc "status=FAIL" "${SIMLOG}" 2>/dev/null)
  CHECKS=$(grep -hc "BB_CHECK" "${SIMLOG}" 2>/dev/null)
  PROC=$(${PY} -c "import json;print(json.load(open('${RES}'))['process_return_code'])" 2>/dev/null)
  SIG=$(${PY} -c "import json;print(json.load(open('${RES}'))['signal'])" 2>/dev/null)
  echo "{\"test\":\"${T}\",\"runner_rc\":${RC},\"process_rc\":\"${PROC}\",\"signal\":\"${SIG}\",\"verdict\":\"${VERDICT}\",\"checks\":${CHECKS},\"fails\":${FAILS}}" >> "${OUT}"
  echo "[selftest] ${T}: rc=${RC} proc_rc=${PROC} sig=${SIG} verdict=${VERDICT} checks=${CHECKS} fails=${FAILS}"
done

# Orphan sweep: no lingering wp_dram_sim children of this session.
ORPH=$(pgrep -f "wp_dram_sim" | wc -l)
echo "[selftest] orphan_count(wp_dram_sim)=${ORPH}"
echo "[selftest] done -> ${OUT}"
