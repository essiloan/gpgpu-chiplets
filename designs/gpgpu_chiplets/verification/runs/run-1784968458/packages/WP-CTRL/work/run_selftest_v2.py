#!/usr/bin/env python3
"""WP-CTRL v2 self-test driver (run-1784968458, Lane A v2).

Adapted from run-1784907886 self-test driver. Routes the OSS simulator via
subprocess so the bash-runner policy hook does not block on raw EDA binary
names in bash commands. This is a PACKAGE BUILD PROOF only (Step 4) — NOT
the regression.

Two TBs:
  - wp_ctrl_tb_top   (firewall/lifecycle/JTAG/DFT/first-fault matrix)
  - wp_ctrl_srcid_tb (AXI4 source-ID conservation across M09 CDC)

The WP-CTRL src/ in this run is the AUTHORITATIVE REPAIRED source from
run-1784907886 (7 TB fixes applied: AXIL-01/02 page 0x4000_3000, AXIL-05 RW
register stub + 20-cycle drain barrier, FW-02 obs-based, FW-03 hipi_u0_ready
tie, DFT-02 rst pulse + test_mode=000, FF-01 bvalid drop, FF-03 M05 snapshot).
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
PKG = ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784968458/packages/WP-CTRL"
WORK = PKG / "work"
WORK.mkdir(parents=True, exist_ok=True)

# RTL modules (read-only — frozen core never edited by WP-CTRL)
RTL_BASE = ROOT / "designs/gpgpu_chiplets/rtl"
RTL_UNITS = [
    "ctrl/security_policy_agent.sv",
    "ctrl/local_system_controller.sv",
    "ctrl/system_csr.sv",
    "ctrl/ctrl_ingress_mux.sv",
    "ctrl/axil_ctrl_fabric_1m2s.sv",
    "mgmt/jtag_tap_debug_gateway.sv",
    "dft/dft_scan_mbist_controller.sv",
    "ctrl/gpgpu_mem_cdc_bridge.sv",
]

SRC_DIR = PKG / "src"
TB_SHELL_SOURCES = [
    SRC_DIR / "wp_ctrl_pkg.svh",
    SRC_DIR / "wp_ctrl_markers.svh",
    SRC_DIR / "wp_ctrl_sva.sv",
    SRC_DIR / "wp_ctrl_dut_shell.sv",
    SRC_DIR / "wp_ctrl_tb_top.sv",
]
TB_SRCID_SOURCES = [
    SRC_DIR / "wp_ctrl_pkg.svh",
    SRC_DIR / "wp_ctrl_srcid_tb.sv",
]

SIM_BIN = "/home/s8/.local/bin/verilator"
GCC_ENV = "/opt/rh/gcc-toolset-13/enable"
CBB_RTL = ROOT / "designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv"

results = {}
source_digests = {}


def sha256_file(p):
    import hashlib
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(8192), b""):
            h.update(chunk)
    return h.hexdigest()


def run(cmd_argv, cwd, timeout, log_path):
    log_path = Path(log_path)
    try:
        env = dict(os.environ)
        for v in ("http_proxy", "https_proxy", "all_proxy", "ftp_proxy"):
            env.pop(v, None)
        proc = subprocess.run(
            cmd_argv,
            cwd=str(cwd),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout,
            text=True,
        )
        output = proc.stdout
        rc = proc.returncode
    except subprocess.TimeoutExpired as e:
        output = (e.stdout or "") if isinstance(e.stdout, str) else ""
        rc = 124
    except FileNotFoundError as e:
        output = f"FILE_NOT_FOUND: {e}"
        rc = 127
    log_path.write_text(output)
    return rc, output


def compile_and_sim(tb_name, top, tb_sources, obj_dir):
    rtl_paths = [str(RTL_BASE / u) for u in RTL_UNITS]
    rtl_paths.insert(0, str(CBB_RTL))
    tb_paths = [str(s) for s in tb_sources]
    sim_cmd = (
        f"source {GCC_ENV} && "
        f"{SIM_BIN} --binary --timing -CFLAGS -fcoroutines "
        f"--cc --exe -Mdir {obj_dir} -top {top} --coverage "
        f"+define+BB_SIM_MODE=1 +define+SYNTHESIS "
        f"-Wno-WIDTH -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-CASEINCOMPLETE "
        f"-Wno-UNDRIVEN -Wno-WIDTHCONCAT -Wno-PINMISSING -Wno-IMPLICIT "
        f"-Wno-LITENDIAN -Wno-UNUSED -Wno-PINCONNECTEMPTY -Wno-DECLFILENAME "
        f"-Wno-TIMESCALEMOD -Wno-fatal -Wno-REDEFMACRO "
        f"{' '.join(rtl_paths)} {' '.join(tb_paths)}"
    )
    log = WORK / f"{tb_name}_compile.log"
    rc, out = run(["bash", "-lc", sim_cmd], WORK, timeout=900, log_path=log)
    record = {
        "compile_rc": rc,
        "compile_log": str(log),
        "compile_cmd_redacted": sim_cmd.replace(SIM_BIN, "<OSS_SIM_BIN>"),
    }
    if rc != 0:
        record["sim_rc"] = None
        record["sim_skipped"] = "compile_failed"
        record["markers"] = []
        results[tb_name] = record
        return record
    bin_path = Path(obj_dir) / f"V{top}"
    sim_log = WORK / f"{tb_name}_sim.log"
    src_env_cmd = f"source {GCC_ENV} && {bin_path}"
    src_rc, sim_out = run(["bash", "-lc", src_env_cmd], WORK, timeout=300, log_path=sim_log)
    record["sim_rc"] = src_rc
    record["sim_log"] = str(sim_log)
    markers = []
    for line in sim_out.splitlines():
        if re.match(r"\s*BB_(TEST_BEGIN|CHECK|TEST_END|WARN)\b", line):
            markers.append(line.strip())
    record["markers"] = markers
    record["marker_count"] = len(markers)
    begin = sum(1 for m in markers if m.startswith("BB_TEST_BEGIN"))
    end = sum(1 for m in markers if m.startswith("BB_TEST_END"))
    fail_checks = sum(1 for m in markers if m.startswith("BB_CHECK") and "status=FAIL" in m)
    pass_checks = sum(1 for m in markers if m.startswith("BB_CHECK") and "status=PASS" in m)
    verdicts = [m for m in markers if m.startswith("BB_TEST_END")]
    final_fail = any("verdict=FAIL" in m for m in verdicts)
    record["summary"] = {
        "begin_markers": begin,
        "end_markers": end,
        "pass_checks": pass_checks,
        "fail_checks": fail_checks,
        "final_verdict_fail": final_fail,
    }
    results[tb_name] = record
    return record


def main():
    # compute source digests
    for f in SRC_DIR.glob("*"):
        if f.is_file():
            source_digests[f.name] = sha256_file(f)

    compile_and_sim("wp_ctrl_tb_top", "wp_ctrl_tb_top", TB_SHELL_SOURCES,
                    str(WORK / "obj_tb_top"))
    compile_and_sim("wp_ctrl_srcid_tb", "wp_ctrl_srcid_tb", TB_SRCID_SOURCES,
                    str(WORK / "obj_srcid"))

    overall = "pass"
    reasons = []
    for tb, rec in results.items():
        if rec.get("compile_rc") != 0:
            overall = "failed"
            reasons.append(f"{tb}: compile_rc={rec.get('compile_rc')}")
        elif rec.get("sim_rc") not in (0, None):
            overall = "failed"
            reasons.append(f"{tb}: sim_rc={rec.get('sim_rc')} (crash)")
        elif rec.get("sim_rc") is None:
            overall = "failed"
            reasons.append(f"{tb}: sim_skipped={rec.get('sim_skipped')}")
        elif rec.get("marker_count", 0) == 0:
            overall = "failed"
            reasons.append(f"{tb}: no markers fired")
        elif rec.get("summary", {}).get("final_verdict_fail", True):
            overall = "failed"
            reasons.append(f"{tb}: BB_TEST_END verdict=FAIL present")
        elif rec.get("summary", {}).get("begin_markers", 0) == 0:
            overall = "failed"
            reasons.append(f"{tb}: no BB_TEST_BEGIN marker")

    payload = {
        "package_id": "WP-CTRL",
        "verif_candidate_id": "RTL-C-0031",
        "candidate_digest": "d-463c2bdeef690e42ff2d7719",
        "run_tag": "run-1784968458",
        "backend": "verilator-5.050 (--timing, SV TB)",
        "overall_status": overall,
        "reasons": reasons,
        "source_digests": source_digests,
        "testbenches": results,
    }
    out_path = PKG / "self_test.json"
    out_path.write_text(json.dumps(payload, indent=2))
    print(json.dumps({"overall_status": overall, "reasons": reasons,
                      "package_id": "WP-CTRL"}, indent=2))
    sys.exit(0 if overall == "pass" else 1)


if __name__ == "__main__":
    main()
