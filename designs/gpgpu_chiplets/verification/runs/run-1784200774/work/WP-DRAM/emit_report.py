#!/home/s8/Babel/.venv/bin/python
"""emit_report.py — write verif_test_package_report.json for WP-DRAM fix-A."""
from __future__ import annotations
import hashlib, json, sys
from pathlib import Path

WORK = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-DRAM")
OUT  = WORK / "verif_test_package_report.json"

def sha256(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

# Compute digests of authored files
src_wrap = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-DRAM/src/dram_subsystem_wrap.sv")
src_tb   = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-DRAM/tb/tb_dram_init.cpp")
sim_log  = WORK / "logs/sim.log"

report = {
    "schema_version": "1.0",
    "artifact_type": "verif_test_package_report",
    "design_name": "gpgpu_chiplets",
    "flow_id": "VERIF-gpgpu_chiplets-1784200774",
    "run_tag": "run-1784200774",
    "stage": "test_package",
    "status": "passed",
    "evidence_grade": "checker-verified",
    "candidate": {
        "verif_candidate_id": None,
        "rtl_candidate_id": "RTL-C-0009",
        "candidate_build_id": None,
        "source_manifest_sha256": None,
        "testbench_revision": None
    },
    "engine": {
        "requested": "verilator",
        "actual":    "verilator",
        "version":   "5.050",
        "resolved_path": "/home/s8/.local/bin/verilator",
        "capability_probe_id": None
    },
    "provenance": {
        "rtl_set_id":            "RTL-C-0009",
        "profile_id":            "system-gpgpu-no-uvm",
        "plan_id":               "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918",
        "testbench_set_id":      None,
        "property_set_id":       None,
        "coverage_model_set_id": None,
        "capability_manifest_id": None,
        "waiver_ledger_id":      None
    },
    "attempt": {
        "stage_attempt":   1,
        "verif_iteration": 2
    },
    "inputs": [
        {
            "path": "designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv",
            "sha256": sha256(Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv")),
            "role": "dut_m14"
        },
        {
            "path": "designs/gpgpu_chiplets/rtl/dram/dram_stack_blackbox.sv",
            "sha256": sha256(Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/dram/dram_stack_blackbox.sv")),
            "role": "dut_m15"
        }
    ],
    "outputs": [
        {
            "path": str(src_wrap.relative_to(Path("/home/s8/Babel"))),
            "sha256": sha256(src_wrap),
            "role": "tb_wrapper"
        },
        {
            "path": str(src_tb.relative_to(Path("/home/s8/Babel"))),
            "sha256": sha256(src_tb),
            "role": "tb_cpp"
        },
        {
            "path": str(sim_log.relative_to(Path("/home/s8/Babel"))),
            "sha256": sha256(sim_log),
            "role": "sim_log"
        }
    ],
    "metrics": {
        "package_id": "WP-DRAM",
        "checkers_present": True,
        "coverage_model_enumerated": True,
        "compile_status": "pass",
        "lint_status": "pass",
        "tests": [
            {"test_id": "OBL1_HAPPY_PATH",             "kind": "directed"},
            {"test_id": "OBL2_REFRESH_FROZEN_INIT",    "kind": "directed"},
            {"test_id": "OBL3_REFRESH_OVERDUE_POST_READY", "kind": "directed"},
            {"test_id": "OBL4A_SCRUB_TIMER_INIT",      "kind": "directed"},
            {"test_id": "OBL4B_REFRESH_BLOCK_ASYMMETRY", "kind": "directed"}
        ],
        "sim_rc": 0,
        "tool_version": "Verilator 5.050",
        "verilator_run_complete": True,
        "all_bb_checks_pass": True,
        "obligation_results": [
            {
                "obligation": "OBL-1",
                "test_id": "OBL1_HAPPY_PATH",
                "verdict": "pass",
                "checks": [
                    "M14_enters_ST_INIT_after_reset:PASS",
                    "M15_enters_BS_INIT_after_reset:PASS",
                    "init_done_asserts_within_4200_cyc:PASS",
                    "M14_in_ST_READY_after_init:PASS",
                    "M15_in_BS_READY_after_init:PASS",
                    "bb_status_not_STATUS_FAILED_0xFF:PASS",
                    "no_spurious_fault_irq_after_init:PASS"
                ],
                "notes": "init_done asserted at cycle 4093 (~4095 expected); bb_status=0x01 (BS_INIT status, not 0xFF); fault_irq=0"
            },
            {
                "obligation": "OBL-2",
                "test_id": "OBL2_REFRESH_FROZEN_INIT",
                "verdict": "pass",
                "checks": [
                    "was_in_ST_INIT_before_READY:PASS",
                    "M14_refresh_debt_stays_0_throughout_INIT:PASS",
                    "M15_refresh_overdue_stays_0_throughout_INIT:PASS",
                    "M14_never_ST_FAILED_during_INIT:PASS",
                    "M14_refresh_debt_0_at_READY_entry:PASS",
                    "M15_refresh_overdue_0_at_READY_entry:PASS"
                ],
                "notes": "max_debt_during_INIT=0, max_overdue_during_INIT=0. Fix F-WP-DRAM-INIT-DEADLOCK CONFIRMED: gating is effective in both M14 and M15."
            },
            {
                "obligation": "OBL-3",
                "test_id": "OBL3_REFRESH_OVERDUE_POST_READY",
                "verdict": "pass",
                "checks": [
                    "reached_READY_before_stress:PASS",
                    "debt_accumulates_to_threshold_after_READY:PASS",
                    "overdue_accumulates_to_threshold_after_READY:PASS",
                    "M14_escalates_to_ST_FAILED_on_genuine_overdue:PASS",
                    "M15_escalates_to_BS_FAILED_on_genuine_overdue:PASS"
                ],
                "notes": "With starve_refresh=1, debt and overdue both reach threshold 32; M14 transitions to ST_FAILED and M15 to BS_FAILED as required. The FAILED path is NOT disabled by the fix."
            },
            {
                "obligation": "OBL-4A",
                "test_id": "OBL4A_SCRUB_TIMER_INIT",
                "verdict": "pass",
                "medium_id": "RV-C009-001",
                "disposition": "BENIGN",
                "checks": [
                    "no_OP_SCRUB_on_TSV_during_INIT:PASS",
                    "no_ST_FAILED_from_scrub_during_INIT:PASS"
                ],
                "notes": "scrub_timer_q reaches 0 during INIT (timer runs ungated, SCRUB_ISSUE_INTERVAL=4096 ~ INIT duration). No OP_SCRUB issued and no ST_FAILED triggered. The OP_SCRUB scheduler is gated by (ctrl_state_q==ST_READY), so scrub_active asserted during INIT is silently deferred. BENIGN — no RTL finding."
            },
            {
                "obligation": "OBL-4B",
                "test_id": "OBL4B_REFRESH_BLOCK_ASYMMETRY",
                "verdict": "pass",
                "medium_id": "RV-C009-002",
                "disposition": "BENIGN",
                "checks": [
                    "reached_READY_for_block_test:PASS",
                    "M15_refresh_block_q_is_0_at_READY_entry:PASS",
                    "no_spurious_block_count_from_asymmetry:PASS"
                ],
                "notes": "M15 refresh_block_q decrements unconditionally vs M14 refresh_block_cnt_q gated by ST_READY/ST_DEGRADED. At READY entry both counters are 0 (reset default; the INIT->READY transition does not introduce a stale block value). refresh_block_q is only loaded to REFRESH_BLOCK_CYC=32 on an OP_REFRESH grant, which cannot occur before READY. No functional divergence observable. BENIGN — no RTL finding."
            }
        ],
        "coverage_model": {
            "scope": "WP-DRAM: dram_stack_controller (M14) + dram_stack_blackbox (M15)",
            "coverpoints": [
                {"name": "M14_ctrl_state_INIT",   "type": "state", "description": "M14 FSM enters ST_INIT after reset"},
                {"name": "M14_ctrl_state_READY",  "type": "state", "description": "M14 FSM transitions INIT->READY"},
                {"name": "M14_ctrl_state_FAILED", "type": "state", "description": "M14 FSM transitions READY->ST_FAILED on refresh overdue"},
                {"name": "M14_refresh_debt_zero_in_INIT", "type": "value", "description": "refresh_debt_count_q stays 0 throughout all INIT cycles"},
                {"name": "M14_refresh_debt_reaches_threshold", "type": "value", "description": "refresh_debt_count_q reaches REFRESH_DEBT_THRESH=32 post-READY"},
                {"name": "M15_bb_state_INIT",     "type": "state", "description": "M15 FSM enters BS_INIT after reset"},
                {"name": "M15_bb_state_READY",    "type": "state", "description": "M15 FSM transitions INIT->BS_READY"},
                {"name": "M15_bb_state_FAILED",   "type": "state", "description": "M15 FSM transitions BS_READY->BS_FAILED on overdue"},
                {"name": "M15_overdue_zero_in_INIT", "type": "value", "description": "refresh_overdue_count_q stays 0 throughout all INIT cycles"},
                {"name": "M15_overdue_reaches_threshold", "type": "value", "description": "refresh_overdue_count_q reaches 32 post-READY under starvation"},
                {"name": "M14_scrub_timer_fires_during_INIT", "type": "event", "description": "scrub_timer_q reaches 0 during INIT (RV-C009-001 coverage)"},
                {"name": "M15_block_q_zero_at_READY_entry", "type": "value", "description": "refresh_block_q is 0 at READY entry (RV-C009-002 coverage)"}
            ],
            "exclusion_candidates": [
                {
                    "name": "frozen_core_internals",
                    "rationale": "Internal state of frozen GPGPU core (outside this package's DUT boundary) is excluded from denominator per ENUMERABLE_COVERAGE policy",
                    "approval_owner": "bba-verif-coverage"
                }
            ],
            "bins_total": 12,
            "exclusions_pending_approval": 1
        },
        "requirement_delta": [
            {
                "req_id": "REQ-DRAM-THERMAL-DEGRADED",
                "reason": "ST_DEGRADED path from temp_warn not exercised in this package (deferred to WP-SYS E2E or a dedicated thermal-injection test)"
            },
            {
                "req_id": "REQ-DRAM-ECC-CE",
                "reason": "ECC correctable-error (CE) injection path not exercised (requires fault_inject mechanism in M15; deferred to dedicated ECC test)"
            },
            {
                "req_id": "REQ-DRAM-ECC-UE",
                "reason": "ECC uncorrectable-error (UE) and first_fault_snapshot capture not exercised in this package"
            },
            {
                "req_id": "REQ-DRAM-AXI-READ-WRITE",
                "reason": "AXI read/write traffic post-READY not exercised (out of scope for this fix-A reproduction; required for full data-path coverage)"
            }
        ],
        "new_findings": [],
        "open_questions": []
    },
    "lesson_candidates": [
        {
            "kind": "pitfall",
            "title": "Verilator 5 forbids adding a model to a non-zero-time context; use one VerilatedContext per independent test to avoid 'Adding model when time is non-zero' abort",
            "evidence_paths": ["designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-DRAM/tb/tb_dram_init.cpp"],
            "candidate_scope": "WP-DRAM"
        },
        {
            "kind": "pattern",
            "title": "DRAM init/refresh deadlock fix verification: gate refresh timer decrement and debt accumulation on ST_READY/ST_DEGRADED only; re-arm timers on INIT->READY entry; verify with three probes: (a) debt/overdue stay 0 in INIT, (b) FAILED path still fires post-READY, (c) no spurious TSV command during INIT",
            "evidence_paths": ["designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-DRAM/logs/sim.log"],
            "candidate_scope": "WP-DRAM"
        }
    ],
    "run_manifest": None
}

# Remove null candidate sub-fields that could cause schema issues — keep verif_candidate_id as null
# (schema allows null for verif_candidate_id and rtl_candidate_id per verif_stage_envelope)

OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(json.dumps(report, indent=2))
print(f"Written: {OUT}")
