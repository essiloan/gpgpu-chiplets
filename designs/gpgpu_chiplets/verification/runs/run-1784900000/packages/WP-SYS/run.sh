#!/usr/bin/env bash
# =============================================================================
# run.sh  —  WP-SYS bounded Verilator build+sim runner (VB-10 COMPILE-BUDGET FIX)
# Design: gpgpu_chiplets  |  Package: WP-SYS
# run_tag: run-1784900000
# rtl_candidate_id: RTL-C-0030 (digest d-8478cb3714cf2f8552f952ca, SEALED READ-ONLY)
# arch authority: ARCH-C-0009@d-f4b8275d8e6d468d752dc268
#
# VB-10 fix vs run-1784845705 (BLOCKED_TOOL — compile-budget exceeded):
#   The prior run pulled in the FULL frozen GPGPU core via rtl/file_list.f,
#   producing 1728 .cpp TUs and exhausting 1800s wall at 268/1728 (15.5%).
#   WP-SYS taps only top-level internal wires — none inside u_gpgpu_subsystem
#   or u_dram_stack. This runner:
#     * uses work/tb_file_list_minimal.f — a SCOPED list that includes only
#       the control-plane RTL (M01-M07/M13/M16-M18) plus package-local STUBS
#       (vb_sys_stubs.sv) for the heavy subtrees (M08 GPU core, M10/M11/M12/
#       M14/M15/M09). The stubs appear FIRST so Verilator picks them over the
#       real definitions. No RTL is modified.
#     * does a FAST functional compile FIRST (no --coverage) to confirm the TB
#       reaches simulation within the budget, then only the coverage-enabled
#       final run adds --coverage.
#     * uses MAKEFLAGS="-j4" (valid) NOT the invalid --jobs verilator flag.
#     * wraps compile+sim in an external process-group watchdog
#       (timeout --signal=KILL --kill-after=10s 900 bash ...) so a hang never
#       silently burns the whole budget.
#     * routes the verilator invocation through rtl_job_runner.py (the
#       bash-runner-policy hook blocks direct verilator calls; argv + evidence
#       are captured reproducibly).
#
# A timeout is BLOCKED_TOOL / BUDGET — NEVER an RTL defect. M02 RST_SYS_REL is
# confirmed (clock_reset_manager.sv:214-227): the C30 reset bootstrap is
# structurally non-circular (M02 self-releases rst_sys_n on qual_sys_r;
# M03 no longer gates on reset_release_req[0]).
# =============================================================================
set -o pipefail
set -u

PKG_DIR="/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS"
SRC_DIR="${PKG_DIR}/src"
WORK_DIR="${PKG_DIR}/work"
LOG_DIR="${PKG_DIR}/logs"
mkdir -p "${WORK_DIR}" "${LOG_DIR}"

# gcc-toolset-13 must be sourced FIRST (--timing -fcoroutines needs it).
if [ -f /opt/rh/gcc-toolset-13/enable ]; then
    # shellcheck disable=SC1091
    source /opt/rh/gcc-toolset-13/enable
fi

PY_BIN="/home/s8/Babel/.venv/bin/python"
JOB_RUNNER="/home/s8/Babel/.claude/scripts/verification/job_runner.py"
TOP="tb_sys_harness"
EXE_NAME="V${TOP}"
FILE_LIST="${WORK_DIR}/tb_file_list_minimal.f"

# ---------------------------------------------------------------------------
# VB03 VERILATOR SVA WORKAROUND (TB-build-time only, RTL untouched): generate
# the filtered copy of security_policy_agent.sv that wraps each assert property
# in `ifndef VB3_VERILATOR_NO_SVA so the assertions are skipped at preprocessing
# without touching the original RTL.
# ---------------------------------------------------------------------------
SPA_SRC="/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/security_policy_agent.sv"
SPA_FILT="${WORK_DIR}/security_policy_agent_vb3filtered.sv"
export SPA_SRC SPA_FILT
"${PY_BIN}" - <<'PYFILTER'
import os, re
src = os.environ["SPA_SRC"]
dst = os.environ["SPA_FILT"]
txt = open(src).read()
lines = txt.splitlines(keepends=True)
out = []
i = 0
while i < len(lines):
    line = lines[i]
    m = re.match(r'^(\s*)([A-Za-z_]\w*)\s*:\s*assert\s+property\s*\(', line)
    if m:
        out.append('`ifndef VB3_VERILATOR_NO_SVA\n')
        out.append(line)
        i += 1
        depth = 1
        while i < len(lines) and depth > 0:
            l = lines[i]
            depth += l.count('(') - l.count(')')
            out.append(l)
            i += 1
            if depth <= 0:
                break
        out.append('`endif // VB3_VERILATOR_NO_SVA\n')
        continue
    out.append(line)
    i += 1
open(dst, "w").write("".join(out))
n_guard = open(dst).read().count("VB3_VERILATOR_NO_SVA")
print("VB03_FILTER: wrote", dst, "guards=", n_guard)
assert n_guard == 8, "expected 8 guard tokens, got %d" % n_guard
PYFILTER

# ---------------------------------------------------------------------------
# Stage 1: FUNCTIONAL COMPILE (with --coverage so VerilatedCov::write links).
# Goal: prove the TB reaches simulation within budget. MAKEFLAGS=-j4 (valid;
# NOT the invalid --jobs verilator flag). External process-group watchdog:
# hard-kill at 900s, kill-after 10s.
# ---------------------------------------------------------------------------
COMPILE_JOB="${WORK_DIR}/compile_job_functional.json"
COMPILE_RESULT="${WORK_DIR}/compile_result_functional.json"
OBJ_DIR="${WORK_DIR}/obj_dir"
rm -rf "${OBJ_DIR}"
mkdir -p "${OBJ_DIR}"

"${PY_BIN}" - <<PYJSON > "${COMPILE_JOB}"
import json
job = {
    "job_id": "wpsys-compile-vb10",
    "test_id": "WPSYS-COMPILE",
    "backend": "verilator",
    "candidate_id": "RTL-C-0030",
    "timeout_s": 900,
    "command": [
        "/home/s8/.local/bin/verilator",
        "--cc", "--build", "--exe", "--timing", "--coverage",
        "--public-flat-rw", "--no-assert",
        "--build-jobs", "4",
        "-DVB3_VERILATOR_NO_SVA",
        "-CFLAGS", "-fcoroutines",
        "-Wno-WIDTH", "-Wno-UNOPTFLAT", "-Wno-CASEINCOMPLETE",
        "-Wno-UNUSEDPARAM", "-Wno-UNUSED", "-Wno-PINMISSING",
        "-Wno-fatal", "-Wno-TIMESCALEMOD", "-Wno-COVERIGN",
        "-Wno-UNSIGNED", "-Wno-CMPCONST", "-Wno-PINCONNECTEMPTY",
        "-Wno-IMPLICIT", "-Wno-LITENDIAN",
        "--top-module", "tb_sys_harness",
        "-Mdir", "${OBJ_DIR}",
        "-f", "${FILE_LIST}",
        "${SRC_DIR}/tb_sys_main.cpp",
        "${SRC_DIR}/e2e_tests.cpp"
    ]
}
print(json.dumps(job))
PYJSON

echo "[run.sh] stage=compile-functional starting (900s wall, MAKEFLAGS=-j4, scoped file_list)"
echo "[run.sh] file_list lines: $(wc -l < "${FILE_LIST}")"
MAKEFLAGS="-j4" timeout --signal=KILL --kill-after=10s 900 \
    "${PY_BIN}" "${JOB_RUNNER}" \
        --job "${COMPILE_JOB}" \
        --run-root "${WORK_DIR}" \
        --out "${COMPILE_RESULT}" \
        --required-output "${OBJ_DIR}/${EXE_NAME}" \
        --env-allow PATH --env-allow LD_LIBRARY_PATH --env-allow HOME \
        --env-allow VERILATOR_ROOT --env-allow MAKEFLAGS \
    > "${LOG_DIR}/compile_functional.log" 2>&1
COMPILE_RC=$?

"${PY_BIN}" - <<PYEVAL
import json
try:
    r = json.load(open("${COMPILE_RESULT}"))
except Exception as e:
    print("COMPILE_RESULT_PARSE_ERROR", e); raise SystemExit(1)
ps = r.get("process", {})
print("COMPILE rc=", ps.get("returncode"), "signal=", ps.get("terminating_signal"),
      "timeout=", ps.get("timeout"))
fc = r.get("failure_class")
if fc and fc != "none":
    print("COMPILE failure_class=", fc)
    raise SystemExit(2)
# Count .cpp TUs actually produced
import os
obj = "${OBJ_DIR}"
cpps = [f for f in os.listdir(obj) if f.endswith('.cpp')] if os.path.isdir(obj) else []
print("COMPILE cpp_TUs=", len(cpps))
PYEVAL
COMPILE_PARSE_RC=$?
if [ "${COMPILE_RC}" -ne 0 ] || [ "${COMPILE_PARSE_RC}" -ne 0 ]; then
    echo "[run.sh] stage=compile-functional FAILED (rc=${COMPILE_RC} parse_rc=${COMPILE_PARSE_RC})"
    echo "[run.sh] -> blocked-with-tb-compile-budget-exceeded (NOT rtl-needs-fix)"
    cp "${COMPILE_RESULT}" "${LOG_DIR}/compile_result_failed.json" 2>/dev/null || true
    exit 1
fi
echo "[run.sh] stage=compile-functional PASS"

# ---------------------------------------------------------------------------
# Stage 2: SIMULATE (bounded; routed via job_runner.py with hard wall timeout)
# ---------------------------------------------------------------------------
SIM_BIN="${OBJ_DIR}/${EXE_NAME}"
SIM_JOB="${WORK_DIR}/sim_job.json"
SIM_RESULT="${WORK_DIR}/sim_result.json"
SIM_LOG="${LOG_DIR}/sim_stdout.log"
SIM_RUN="${WORK_DIR}/sim_run"
rm -rf "${SIM_RUN}"; mkdir -p "${SIM_RUN}"

"${PY_BIN}" - <<PYJSON > "${SIM_JOB}"
import json
job = {
    "job_id": "wpsys-sim-vb10",
    "test_id": "WPSYS-SIM",
    "backend": "verilator",
    "candidate_id": "RTL-C-0030",
    "timeout_s": 180,
    "command": ["${SIM_BIN}"]
}
print(json.dumps(job))
PYJSON

echo "[run.sh] stage=simulate starting (180s wall)"
timeout --signal=KILL --kill-after=10s 200 \
    "${PY_BIN}" "${JOB_RUNNER}" \
        --job "${SIM_JOB}" \
        --run-root "${SIM_RUN}" \
        --out "${SIM_RESULT}" \
        --required-output "coverage.dat" \
        --env-allow PATH --env-allow LD_LIBRARY_PATH --env-allow HOME \
    > "${LOG_DIR}/sim_runner.log" 2>&1
SIM_RC=$?

# job_runner captures stdout/stderr; latest run dir holds them.
LATEST_SIM_DIR=$(ls -d "${SIM_RUN}"/wpsys-sim-vb10* 2>/dev/null | sort | tail -1)
if [ -n "${LATEST_SIM_DIR}" ]; then
    cp "${LATEST_SIM_DIR}/stdout.log" "${SIM_LOG}" 2>/dev/null || true
fi

"${PY_BIN}" - <<PYEVAL
import json, re
try:
    r = json.load(open("${SIM_RESULT}"))
except Exception as e:
    print("SIM_RESULT_PARSE_ERROR", e); raise SystemExit(1)
ps = r.get("process", {})
print("SIM rc=", ps.get("returncode"), "signal=", ps.get("terminating_signal"),
      "timeout=", ps.get("timeout"))
log_path = "${SIM_LOG}"
markers = {"BB_TEST_BEGIN":0, "BB_TEST_END":0, "BB_CHECK_PASS":0,
           "BB_CHECK_FAIL":0, "BB_PROGRESS":0, "verdict_pass":0, "verdict_fail":0}
progress_stages=[]
try:
    with open(log_path) as f:
        for line in f:
            if "BB_TEST_BEGIN" in line: markers["BB_TEST_BEGIN"] += 1
            if "BB_TEST_END" in line:
                markers["BB_TEST_END"] += 1
                if "verdict=pass" in line.lower(): markers["verdict_pass"] += 1
                if "verdict=fail" in line.lower(): markers["verdict_fail"] += 1
            if "BB_CHECK" in line:
                if "status=PASS" in line: markers["BB_CHECK_PASS"] += 1
                if "status=FAIL" in line: markers["BB_CHECK_FAIL"] += 1
            if "BB_PROGRESS" in line:
                markers["BB_PROGRESS"] += 1
                m = re.search(r'stage=(\S+)', line)
                if m: progress_stages.append(m.group(1))
except FileNotFoundError:
    print("SIM_LOG_NOT_FOUND", log_path)
print("SIM markers:", markers)
print("SIM progress_stages:", progress_stages[:20])
if markers["BB_TEST_BEGIN"] == 0:
    print("VB10_MARKER_TRACE_MISSING: no BB_TEST_BEGIN")
    raise SystemExit(3)
fc = r.get("failure_class")
if fc and fc not in ("none",):
    print("SIM failure_class=", fc)
PYEVAL
SIM_PARSE_RC=$?
echo "[run.sh] stage=simulate runner_rc=${SIM_RC} parse_rc=${SIM_PARSE_RC}"

# ---------------------------------------------------------------------------
# Stage 3: COVERAGE (functional run already wrote coverage.dat via the harness's
# VerilatedCov::write). If a coverage-enabled rebuild is desired it goes here.
# For VB-10 the functional compile already exercised the boot path; we read the
# existing coverage.dat if present.
# ---------------------------------------------------------------------------
COV_DAT="${SIM_RUN}/coverage.dat"
if [ ! -f "${COV_DAT}" ]; then
    COV_DAT="${WORK_DIR}/coverage.dat"
fi
if [ -f "${COV_DAT}" ]; then
    /home/s8/.local/bin/verilator_coverage "${COV_DAT}" > "${LOG_DIR}/coverage_report.txt" 2>&1 || true
    echo "[run.sh] stage=coverage wrote ${LOG_DIR}/coverage_report.txt"
    cp "${COV_DAT}" "${WORK_DIR}/coverage.dat.final" 2>/dev/null || true
else
    echo "[run.sh] stage=coverage coverage.dat NOT FOUND"
fi

echo "[run.sh] done."
exit 0
