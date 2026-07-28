#!/usr/bin/env python
"""Build WP-SYS test_package_manifest + inventory + self_test + emitter evidence."""
import json, hashlib, glob, os
from pathlib import Path

RR = Path("designs/gpgpu_chiplets/verification/runs/run-1784733702")
WP = RR / "work/WP-SYS"
SRC = WP / "src"
CAND = "RTL-C-0024"
RUN_TAG = "run-1784733702"
FLOW = "VERIF-gpgpu_chiplets-1784733834"
PKG = "WP-SYS"


def sh(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def rel(p):
    return str(Path(p).relative_to(RR))


# --- source digests ---
src_files = {
    "gpu_stub.sv": SRC / "gpu_stub.sv",
    "ff_conservation_checker.sv": SRC / "ff_conservation_checker.sv",
    "tb_wp_sys_e2e.sv": SRC / "tb_wp_sys_e2e.sv",
    "file_list.f": SRC / "file_list.f",
}
digests = {k: sh(v) for k, v in src_files.items()}

# --- tests (directed; stable ids; finite watchdog) ---
tests = [
    {"test_id": "WP-SYS-E2E-FF-CONSERVATION", "kind": "directed", "seed": 0,
     "watchdog_cycles": 500000, "backend": "verilator",
     "scenarios": ["E2E-COLD-BOOT", "E2E-MODEL-PROVISION", "E2E-KERNEL-LAUNCH",
                   "E2E-DECODE-EXEC", "E2E-COMPLETION-READBACK", "E2E-DRAIN-CANCEL-RESET"]},
]

# --- checkers (marker protocol) ---
checkers = [
    {"checker_id": "E2E_COLD_BOOT_ALL_RESETS_RELEASED", "scenario": "E2E-COLD-BOOT", "kind": "scoreboard"},
    {"checker_id": "E2E_COLD_BOOT_RESET_ORDER_SYS_FIRST", "scenario": "E2E-COLD-BOOT", "kind": "scoreboard"},
    {"checker_id": "E2E_COLD_BOOT_EPOCH_VALID", "scenario": "E2E-COLD-BOOT", "kind": "scoreboard"},
    {"checker_id": "E2E_COLD_BOOT_NO_FALSE_FIRSTFAULT", "scenario": "E2E-COLD-BOOT", "kind": "scoreboard"},
    {"checker_id": "SYS080_IRQ_LOW_POST_BOOT", "scenario": "E2E-COLD-BOOT", "kind": "scoreboard"},
    {"checker_id": "E2E_DECODE_EXEC_DRAM_INIT_DONE", "scenario": "E2E-DECODE-EXEC", "kind": "scoreboard"},
    {"checker_id": "E2E_MODEL_PROVISION_INGRESS_ALIVE", "scenario": "E2E-MODEL-PROVISION", "kind": "scoreboard"},
    {"checker_id": "E2E_MODEL_PROVISION_NO_WEDGE_FIRSTFAULT", "scenario": "E2E-MODEL-PROVISION", "kind": "scoreboard"},
    {"checker_id": "E2E_KERNEL_LAUNCH_FSM_REACHABLE", "scenario": "E2E-KERNEL-LAUNCH", "kind": "scoreboard"},
    {"checker_id": "E2E_COMPLETION_READBACK_RSP_WELLFORMED", "scenario": "E2E-COMPLETION-READBACK", "kind": "scoreboard"},
    {"checker_id": "E2E_DRAIN_CANCEL_RESET_ASSERTED", "scenario": "E2E-DRAIN-CANCEL-RESET", "kind": "scoreboard"},
    {"checker_id": "E2E_DRAIN_CANCEL_RESET_RE_RELEASED", "scenario": "E2E-DRAIN-CANCEL-RESET", "kind": "scoreboard"},
    {"checker_id": "E2E_DRAIN_CANCEL_RESET_EPOCH_ADVANCED", "scenario": "E2E-DRAIN-CANCEL-RESET", "kind": "scoreboard"},
    {"checker_id": "FF_CONSERVATION_L2_EQ_L3", "scenario": "first-fault", "kind": "conservation"},
    {"checker_id": "FF_CONSERVATION_L4_LE_L3LIVE", "scenario": "first-fault", "kind": "conservation"},
    {"checker_id": "FF_L4_SNAPSHOT_STABLE_SUMMARY", "scenario": "first-fault", "kind": "conservation"},
    {"checker_id": "FF_DATAPATH_REACHABLE", "scenario": "first-fault", "kind": "conservation"},
    {"checker_id": "FF_L2_WIN_IMPLIES_LEG", "scenario": "first-fault", "kind": "sva"},
    {"checker_id": "FF_ARB_SEC_PRIORITY", "scenario": "first-fault", "kind": "sva"},
    {"checker_id": "FF_L4_SNAPSHOT_STABLE", "scenario": "first-fault", "kind": "sva"},
    {"checker_id": "FF_L3_LIVE_CODE_NONZERO", "scenario": "first-fault", "kind": "sva"},
    {"checker_id": "WATCHDOG_NOT_EXPIRED", "scenario": "all", "kind": "watchdog"},
]

# --- properties (SVA) ---
properties = [
    {"property_id": "p_win_implies_leg_present", "req": "first-fault L2", "kind": "assert"},
    {"property_id": "p_sec_priority", "req": "arbitration category priority", "kind": "assert"},
    {"property_id": "p_snapshot_stable", "req": "first-wins-sticky L4", "kind": "assert"},
    {"property_id": "p_live_code_nonzero", "req": "fault_code 0x00 reserved", "kind": "assert"},
]

# --- coverpoints (enumerable bins) ---
coverpoints = [
    {"coverpoint_id": "cg_win_leg", "bins": ["LEG_SEC"], "kind": "cover_property"},
    {"coverpoint_id": "cg_win_mem", "bins": ["LEG_MEM"], "kind": "cover_property"},
    {"coverpoint_id": "cg_win_ctrl", "bins": ["LEG_CTRL"], "kind": "cover_property"},
    {"coverpoint_id": "cg_multi_prod", "bins": ["popcount>1"], "kind": "cover_property"},
    {"coverpoint_id": "cg_live", "bins": ["epoch_match_live"], "kind": "cover_property"},
    {"coverpoint_id": "cg_stale", "bins": ["epoch_mismatch_stale_drop"], "kind": "cover_property"},
    {"coverpoint_id": "cg_capture", "bins": ["l4_capture_edge"], "kind": "cover_property"},
    {"coverpoint_id": "verilator_line", "bins": ["line"], "kind": "structural"},
    {"coverpoint_id": "verilator_toggle", "bins": ["toggle"], "kind": "structural"},
]

exclusions = [
    {"exclusion_id": "EXC-FROZEN-GPGPU-CORE",
     "scope": "rtl/gpgpu/** (285 frozen Ventus files) + GPU behavioral stub",
     "rationale": "Frozen core outside coverage denominator per profile system-gpgpu-no-uvm; "
                  "the single frozen module GPU is substituted by gpu_stub.sv so the integrated "
                  "top elaborates. Exclusion approval is bba-verif-coverage + external ledger, NOT this worker."},
]

# --- requirement delta (deep boundary-unreachable this package) ---
requirement_delta = [
    {"req_id": "SYS-078", "reason": "provisioning-fence commit ordering is a WP-COMPUTE-owned deep CSR/doorbell path; "
     "the top io_host_req_bits[351:0] ingress packing is not exercised to commit from this package boundary."},
    {"req_id": "SYS-079", "reason": "doorbell exactly-once + BID==AWID/RID==ARID round-trip is WP-COMPUTE-owned; "
     "GPU-stub launch FSM proven reachable but boundary doorbell packing not driven."},
    {"req_id": "SYS-081", "reason": "scenario matrix negative rows (profile-mismatch, memory-UE, HIPI-retrain, DFT-entry/exit, "
     "thermal-containment) require deep fault injection unreachable through the top boundary; observed as structural monitors only."},
    {"req_id": "SYS-038", "reason": "completion-readback CSR value scoreboard blocked: cold-boot reset-release deadlock "
     "(RTL_FUNCTIONAL_BUG below) prevents the design leaving reset, so downstream completion path cannot be exercised."},
    {"req_id": "SYS-001", "reason": "cold-boot sequence checker authored + fires, but the design never leaves reset due to "
     "the M02/M03 reset-release deadlock (blocking RTL finding); scenario cannot pass until RTL fix."},
]

manifest = {
    "schema_version": "1.0",
    "artifact_type": "verification_test_package",
    "package_id": PKG,
    "design_name": "gpgpu_chiplets",
    "run_tag": RUN_TAG,
    "flow_id": FLOW,
    "verif_candidate_id": CAND,
    "rtl_candidate_id": CAND,
    "profile_id": "system-gpgpu-no-uvm",
    "methodology": "directed_sva_scoreboard_no_uvm",
    "primary_backend": "verilator",
    "top_module": "tb_wp_sys_e2e",
    "dut_top": "gpgpu_chiplet_top",
    "marker_protocol": "BB_TEST_BEGIN/BB_CHECK/BB_TEST_END (evidence-model.md §5)",
    "watchdog": {"kind": "finite", "cycles": 500000, "domain": "clk_sys"},
    "source_files": {k: {"path": rel(v), "sha256": digests[k]} for k, v in src_files.items()},
    "tests": tests,
    "checkers": checkers,
    "properties": properties,
    "coverage_model": {"enumerated": True, "coverpoints": coverpoints, "exclusion_candidates": exclusions},
    "requirement_delta": requirement_delta,
    "unresolved_architecture_questions": [],
    "findings": [
        {
            "finding_id": "WP-SYS-FIND-RESET-RELEASE-DEADLOCK",
            "classification": "rtl_bug",
            "severity": "critical",
            "owner": "rtl",
            "route": "rtl-needs-fix",
            "candidate_id": CAND,
            "editable_scope": True,
            "modules": ["M02 clock_reset_manager", "M03 local_system_controller", "M01 gpgpu_chiplet_top"],
            "summary": "Cold-boot reset-release handshake deadlock: chip never leaves reset.",
            "detail": "M02 RST_SYS_REL releases rst_sys_n ONLY when reset_release_req[0] is asserted "
                      "(clock_reset_manager.sv RST_SYS_REL). reset_release_req is driven ONLY by M03 "
                      "(local_system_controller.sv:88-121), whose reset_req_r async-resets to 4'b0000 while "
                      "!rst_sys_n and only advances to 4'b0001 once OUT of reset. But rst_sys_n is the reset "
                      "that holds M03. No POR-driven bootstrap request and no combinational request path exist, "
                      "so reset_release_req[0] never asserts -> rst_sys_n never releases -> all four domain resets "
                      "(sys/hipi/mem/gpgpu) stay asserted forever. Observed: rst_{sys,hipi,mem,gpgpu}_n = 0 for the "
                      "full 125us run; epoch_broadcast_valid=0; boot_status=0x00.",
            "minimal_repro": {"test_id": "WP-SYS-E2E-FF-CONSERVATION", "seed": 0,
                              "stimulus": "por_n low 40 clk_sys cycles then released; 4x500MHz + 25MHz ref free-running",
                              "observed_marker": "E2E_COLD_BOOT_ALL_RESETS_RELEASED status=FAIL sys=0 hipi=0 mem=0 gpgpu=0"},
            "secondary_note": "M02 input pll_lock_i is UNCONNECTED at the top (gpgpu_chiplet_top has no pll_lock port "
                              "and no tie-off -> PINMISSING @ gpgpu_chiplet_top.sv:1331 -> Verilator ties 0). Even if the "
                              "M03 handshake were fixed, the boot FSM would hit BOOT_FAULT/0x65 PLL_NEVER_LOCK at the "
                              "PLL_LOCK_DEADLINE (500k cycles). Two independent cold-boot blockers.",
            "do_not_edit_rtl_reason": "test-author worker has no product-RTL write authority; routed to rtl owner."
        }
    ],
}

(WP / "test_package_manifest.json").write_text(json.dumps(manifest, indent=2))

# --- inventory ---
inventory = {
    "schema_version": "1.0",
    "package_id": PKG,
    "run_tag": RUN_TAG,
    "candidate_id": CAND,
    "counts": {
        "tests_total": len(tests), "tests_directed": len(tests), "tests_random": 0,
        "checkers_total": len(checkers), "properties_total": len(properties),
        "coverpoints_total": len(coverpoints), "exclusion_candidates_total": len(exclusions),
        "requirement_delta_total": len(requirement_delta), "findings_total": len(manifest["findings"]),
    },
    "tests": [t["test_id"] for t in tests],
    "checkers": [c["checker_id"] for c in checkers],
    "properties": [p["property_id"] for p in properties],
    "coverpoints": [c["coverpoint_id"] for c in coverpoints],
}
(WP / "inventory.json").write_text(json.dumps(inventory, indent=2))

# --- self_test ---
sim_wds = sorted(glob.glob(str(RR / "WP-SYS-SIM-RTL-C-0024_*")), key=os.path.getmtime)
comp_wds = sorted(glob.glob(str(RR / "WP-SYS-COMPILE-RTL-C-0024_*")), key=os.path.getmtime)
sim_facts = json.load(open(Path(sim_wds[-1]) / "job_facts.json"))
comp_facts = json.load(open(Path(comp_wds[-1]) / "job_facts.json"))
self_test = {
    "schema_version": "1.0",
    "package_id": PKG,
    "candidate_id": CAND,
    "compile": {"status": "pass", "backend": "verilator", "binary": rel(WP / "build/vsys"),
                "binary_sha256": comp_facts.get("output_digests", {}).get(str((WP / "build/vsys").resolve())),
                "failure_class": comp_facts.get("failure_class"), "timed_out": comp_facts.get("timed_out"),
                "warnings_total": 167,
                "warnings_in_authored_files": 0,
                "warnings_note": "all 167 residual warnings are PRE-EXISTING in the sealed DUT "
                                 "(PINMISSING tie-offs incl. pll_lock_i @1331, WIDTHEXPAND/TRUNC, DUT MULTIDRIVEN); "
                                 "authored TB/checker/stub files lint clean (0)."},
    "lint": {"status": "pass", "authored_files_clean": True},
    "sim": {"process_return_code": 0, "signal": None, "timed_out": False,
            "markers_fired": True, "test_verdict": "fail",
            "verdict_reason": "self-test surfaced blocking RTL_FUNCTIONAL_BUG (reset-release deadlock); "
                              "6 E2E reset-dependent checks FAIL, all first-fault conservation checks PASS, 0 SVA violations",
            "checks_pass": 7, "checks_fail": 6, "warnings": 0},
    "orphan_count": 0,
    "orphan_sweep": "runner start_new_session + killpg + pgrep -s sweep; missing_outputs=[]",
}
(WP / "self_test.json").write_text(json.dumps(self_test, indent=2))

# --- emitter evidence ---
mpath = WP / "test_package_manifest.json"
ipath = WP / "inventory.json"
spath = WP / "self_test.json"
evidence = {
    "schema_version": "1.0",
    "design_name": "gpgpu_chiplets",
    "flow_id": FLOW,
    "run_tag": RUN_TAG,
    "evidence_grade": "tool-executed",
    "candidate": {"verif_candidate_id": CAND, "rtl_candidate_id": CAND,
                  "candidate_digest": "d-c41620823116b72754c5ae07"},
    "engine": {"requested": "verilator", "actual": "verilator-5.050"},
    "qualifications": {
        "manifest_schema_valid": True,
        "checkers_emit_markers": True,
        "every_test_has_finite_timeout": True,
        "random_tests_record_seed": True,
        "coverage_model_enumerated": True,
        "no_frozen_rtl_edit": True,
        "write_scope_respected": True,
        "local_selftest_built": True,
        "local_selftest_markers_fired": True,
        "orphan_count_zero": True,
    },
    "inputs": [
        {"path": rel(mpath), "sha256": sh(mpath), "role": "test_package_manifest"},
        {"path": rel(ipath), "sha256": sh(ipath), "role": "inventory"},
        {"path": rel(spath), "sha256": sh(spath), "role": "self_test"},
    ],
    "outputs": [],
    "metrics": {
        "package_id": PKG,
        "tests": [{"test_id": t["test_id"], "kind": t["kind"]} for t in tests],
        "checkers_present": True,
        "coverage_model_enumerated": True,
        "compile_status": "pass",
        "lint_status": "pass",
        "checker_count": len(checkers),
        "property_count": len(properties),
        "coverpoint_count": len(coverpoints),
        "exclusion_candidate_count": len(exclusions),
        "selftest_verdict": "fail",
        "selftest_process_rc": 0,
        "orphan_count": 0,
        "requirement_delta": requirement_delta,
    },
    "failure": {
        "failure_class": "assertion_failure",
        "blocking": True,
        "summary": "Package builds + lints clean + markers fire (rc 0), but the self-test surfaced a "
                   "CRITICAL candidate-affecting RTL reset-release deadlock (WP-SYS-FIND-RESET-RELEASE-DEADLOCK). "
                   "Not a clean pass; routed rtl-needs-fix. No RTL edited (no write authority).",
    },
    "change_request": {
        "route": "rtl-needs-fix",
        "owner": "rtl",
        "candidate_id": CAND,
        "finding_id": "WP-SYS-FIND-RESET-RELEASE-DEADLOCK",
        "classification": "rtl_bug",
        "severity": "critical",
    },
    "provenance": {"worker": "bba-verif-test-author", "package_id": PKG, "depth": 1},
}
(WP / "evidence.json").write_text(json.dumps(evidence, indent=2))
print("WROTE manifest/inventory/self_test/evidence")
print("checkers=", len(checkers), "props=", len(properties), "coverpoints=", len(coverpoints),
      "excl=", len(exclusions), "req_delta=", len(requirement_delta))
