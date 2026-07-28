#!/home/s8/Babel/.venv/bin/python
"""Emit the typed rtl_static_report.json for RTL-C-0026, self-validated against schema."""
import json, hashlib, sys
from pathlib import Path

SCHEMA = Path("/home/s8/Babel/.claude/schemas/rtl_static_report.schema.json")
OUT = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/rtl_static_report.json")
JL = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs")
M13JL = Path("/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/m13/job_logs")

def dig(p):
    p = Path(p)
    return hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else None

def cmddig(rp):
    c = json.load(open(rp))["command"]
    return hashlib.sha256(json.dumps(c).encode()).hexdigest()

SLANG_RP = "/home/s8/.local/bin/slang"
VERI_RP = "/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator"
SLANG_V = "11.0.0+7ddf4059f"
VERI_V = "Verilator 5.050 2026-07-01 rev v5.050"

tool_evidence = [
  {
    "tool": "slang", "executable_realpath": SLANG_RP, "version": SLANG_V,
    "command_profile_digest": cmddig(JL/"RTL-C-0026-LINT-304.result.json"),
    "exit_code": 5, "timeout": False, "signal": None,
    "expected_files": 304, "analyzed_files": 304, "top": None,
    "native_report_sha256": dig(JL/"RTL-C-0026-LINT-304.stdout.log"),
    "errors": 20, "warnings": 0, "violations": 0,
    "proven": None, "falsified": None, "unprocessed": None, "waived": 20,
    "status": "pass",
    "setup_diagnostics": [
      "job_id=RTL-C-0026-LINT-304; engine=slang lint-only over sealed RTL-C-0026 304-file set (argv in result.json)",
      "rc=5: 20 'design element does not have a time scale defined' diagnostics -- ALL in frozen-core cbb/rtl/gpgpu_chiplets_cbb.sv (byte-identical to RTL-C-0024/25)",
      "the changed file clock_reset_manager.sv appears in ZERO diagnostics",
      "profile.syntax_style=advisory -> frozen-core timescale advisories, NOT fix-scope real errors; typed pass on the advisory axis; evidence_grade capped at syntax-style for this tool",
      "waived=20 records the frozen-core timescale advisories carried unchanged from RTL-C-0025"
    ]
  },
  {
    "tool": "slang", "executable_realpath": SLANG_RP, "version": SLANG_V,
    "command_profile_digest": cmddig(JL/"RTL-C-0026-SLANG-VER.result.json"),
    "exit_code": 0, "timeout": False, "signal": None,
    "expected_files": 1, "analyzed_files": 1, "top": None,
    "native_report_sha256": dig(JL/"RTL-C-0026-SLANG-VER.stdout.log"),
    "errors": 0, "warnings": 0, "violations": 0,
    "proven": None, "falsified": None, "unprocessed": None, "waived": None,
    "status": "pass",
    "setup_diagnostics": [
      "job_id=RTL-C-0026-SLANG-VER; version probe + changed-file focused lint; native_stdout='slang version 11.0.0+7ddf4059f'"
    ]
  },
  {
    "tool": "slang", "executable_realpath": SLANG_RP, "version": SLANG_V,
    "command_profile_digest": cmddig(JL/"RTL-C-0026-LINT-CHANGED2.result.json"),
    "exit_code": 0, "timeout": False, "signal": None,
    "expected_files": 1, "analyzed_files": 1, "top": None,
    "native_report_sha256": dig(JL/"RTL-C-0026-LINT-CHANGED2.stdout.log"),
    "errors": 0, "warnings": 0, "violations": 0,
    "proven": None, "falsified": None, "unprocessed": None, "waived": None,
    "status": "pass",
    "setup_diagnostics": [
      "job_id=RTL-C-0026-LINT-CHANGED2; changed-file (clock_reset_manager.sv) focused lint",
      "native_stdout='Build succeeded: 0 errors, 0 warnings' -- the sole delta file is clean of new real errors",
      "clock_reset_manager.sv sha256=b0a560aec588d9eb346b3ce64f41af311e23652c0fcd86ee50a234a01ffc422c (sealed RTL-C-0026 delta)"
    ]
  },
  {
    "tool": "verilator", "executable_realpath": VERI_RP, "version": VERI_V,
    "command_profile_digest": cmddig(JL/"RTL-C-0026-ELAB-TOP.result.json"),
    "exit_code": 0, "timeout": False, "signal": None,
    "expected_files": 33, "analyzed_files": 33, "top": "gpgpu_chiplet_top",
    "native_report_sha256": dig(JL/"RTL-C-0026-ELAB-TOP.stdout.log"),
    "errors": 0, "warnings": None, "violations": 0,
    "proven": None, "falsified": None, "unprocessed": None, "waived": None,
    "status": "pass",
    "setup_diagnostics": [
      "job_id=RTL-C-0026-ELAB-TOP; engine=verilator lint-only top-module=gpgpu_chiplet_top -f elab_top.f (argv in result.json)",
      "native_stdout='Built from 4.080 MB sources in 33 modules' -- chiplet-top integration scope elaborated, rc=0, 0 errors",
      "elaborated_top=gpgpu_chiplet_top matches expected top; analyzed 33 == expected 33 -> no partial",
      "residual diagnostics are CMPCONST/UNSIGNED style WARNINGS in io/axi_mem_fabric_2m1s.sv (constant-range compares), not errors -> compile-elaborated floor MET"
    ]
  },
  {
    "tool": "verilator", "executable_realpath": VERI_RP, "version": VERI_V,
    "command_profile_digest": cmddig(JL/"RTL-C-0026-WPSYS-COMPILE.result.json"),
    "exit_code": 0, "timeout": False, "signal": None,
    "expected_files": None, "analyzed_files": None, "top": "tb_wp_sys_e2e",
    "native_report_sha256": dig(JL/"RTL-C-0026-WPSYS-COMPILE.stdout.log"),
    "errors": 0, "warnings": 0, "violations": 0,
    "proven": None, "falsified": None, "unprocessed": None, "waived": None,
    "status": "pass",
    "setup_diagnostics": [
      "job_id=RTL-C-0026-WPSYS-COMPILE; engine=verilator binary+timing coverage build top-module=tb_wp_sys_e2e -f wp_sys.f -o vsys (argv in result.json)",
      "rc=0, duration 11.42s, binary built at static_RTL-C-0026/build/vsys",
      "DUT bytes sourced from candidates/RTL-C-0026/src (sealed); clock_reset_manager.sv=b0a560ae (delta)"
    ]
  },
  {
    "tool": "verilator", "executable_realpath": VERI_RP, "version": VERI_V,
    "command_profile_digest": cmddig(JL/"RTL-C-0026-WPSYS-SIM.result.json"),
    "exit_code": 0, "timeout": False, "signal": None,
    "expected_files": None, "analyzed_files": None, "top": "tb_wp_sys_e2e",
    "native_report_sha256": dig(JL/"RTL-C-0026-WPSYS-SIM.stdout.log"),
    "errors": 8, "warnings": 0, "violations": 924,
    "proven": None, "falsified": None, "unprocessed": None, "waived": None,
    "status": "fail",
    "setup_diagnostics": [
      "job_id=RTL-C-0026-WPSYS-SIM; ./vsys +verilator+rand+reset+2 -- THE KEY reset+epoch gate; runner_status=pass (ran to completion, rc=0)",
      "13 named E2E checks PASS incl. E2E_COLD_BOOT_EPOCH_VALID PASS (epoch_valid=1 epoch=0x0002) [was FAIL on RTL-C-0025] and E2E_DRAIN_CANCEL_RESET_EPOCH_ADVANCED PASS [was FAIL on RTL-C-0025]",
      "E2E_COLD_BOOT_ALL_RESETS_RELEASED PASS(sys=1 hipi=1 mem=1 gpgpu=1); RESET_ORDER_SYS_FIRST PASS; DRAIN_CANCEL_RESET_RE_RELEASED PASS; NO_FALSE_FIRSTFAULT PASS",
      "FF_CONSERVATION_L2_EQ_L3 PASS(arb=68 stale=68); FF_CONSERVATION_L4_LE_L3LIVE PASS; FF_DATAPATH_REACHABLE PASS; FF_L4_SNAPSHOT_STABLE_SUMMARY PASS",
      "the ONLY FAIL is FF_ARB_SEC_PRIORITY x924 (win_leg=2) aggregating to sva_err=8 -> total_errors=8; tool status=fail records that FF_ARB assertion honestly",
      "Excluding FF_ARB (out-of-scope carried M01 defect, finding F-CARRY-FF-ARB): reset+epoch fix-scope = 0 errors",
      "NOTE: TB embeds a stale label candidate=RTL-C-0024 in BB_TEST_BEGIN, but compiled DUT bytes are the sealed RTL-C-0026 set (clock_reset_manager.sv=b0a560ae); label cosmetic, not a byte-provenance signal"
    ]
  },
]

# Mutation suite — 4 mutations, all CAUGHT (verilator-built, run via runner)
tool_evidence.append({
  "tool": "verilator", "executable_realpath": VERI_RP, "version": VERI_V,
  "command_profile_digest": cmddig(JL/"RTL-C-0026-MUT-me1-SIM.result.json"),
  "exit_code": 0, "timeout": False, "signal": None,
  "expected_files": 4, "analyzed_files": 4, "top": "tb_wp_sys_e2e",
  "native_report_sha256": dig(JL/"RTL-C-0026-MUT-me1-SIM.stdout.log"),
  "errors": None, "warnings": None, "violations": None,
  "proven": None, "falsified": None, "unprocessed": None, "waived": None,
  "status": "pass",
  "setup_diagnostics": [
    "MUTATION-KILL-SUITE against the RTL-C-0026 epoch fix (clock_reset_manager.sv). All 4 mutations CAUGHT; status=pass records the suite's discriminating power (each mutant produced a DISTINCT failure signature vs the clean RTL-C-0026 sim).",
    "me1 (re-insert the unconditional epoch_valid_r<=1'b0 pulse-clear that this fix DELETED) -> E2E_COLD_BOOT_EPOCH_VALID FAIL (epoch_valid=0) + E2E_DRAIN_CANCEL_RESET_EPOCH_ADVANCED FAIL; total_errors=10. CAUGHT (native log me1-SIM).",
    "me2 (drop the !epoch_inc_done guard) -> epoch runaway: EPOCH_VALID epoch=0x0040, EPOCH_ADVANCED epoch_before=0x1907 epoch_after=0x0047 (vs clean held 0x0002). CAUGHT (native log me2-SIM).",
    "m1 (restore the deadlock reset gate) -> E2E_COLD_BOOT_ALL_RESETS_RELEASED FAIL(sys=0 hipi=0 mem=0 gpgpu=0), RESET_ORDER FAIL, EPOCH_VALID FAIL; watchdog to sim_time 124999000000 (vs clean 13943000000). CAUGHT (native log m1-SIM).",
    "m6 (break reset-release order) -> E2E_COLD_BOOT_ALL_RESETS_RELEASED FAIL(sys=1 hipi=0 mem=0 gpgpu=0); watchdog to 124999000000. CAUGHT (native log m6-SIM).",
    "mutant native logs: me1=%s me2=%s m1=%s m6=%s" % (
      dig(JL/"RTL-C-0026-MUT-me1-SIM.stdout.log"), dig(JL/"RTL-C-0026-MUT-me2-SIM.stdout.log"),
      dig(JL/"RTL-C-0026-MUT-m1-SIM.stdout.log"), dig(JL/"RTL-C-0026-MUT-m6-SIM.stdout.log"))
  ]
})

# M13 no-regression (this round's one new job) — SEALED RTL-C-0026 hipi bytes
tool_evidence.append({
  "tool": "verilator", "executable_realpath": VERI_RP, "version": VERI_V,
  "command_profile_digest": cmddig(M13JL/"RTL-C-0026-M13-REGRESSION.result.json"),
  "exit_code": 0, "timeout": False, "signal": None,
  "expected_files": 2, "analyzed_files": 2, "top": "tb_m13_mailbox_fsm",
  "native_report_sha256": dig(M13JL/"RTL-C-0026-M13-REGRESSION.stdout.log"),
  "errors": 0, "warnings": 0, "violations": 0,
  "proven": None, "falsified": None, "unprocessed": None, "waived": None,
  "status": "pass",
  "setup_diagnostics": [
    "job_id=RTL-C-0026-M13-REGRESSION; M13 directed regression mirrored from M13_repro_RTL-C-0021 against SEALED RTL-C-0026 hipi_ctrl_cdc_bridge bytes (clean rebuild, no stale obj_dir); run via rtl_job_runner.py",
    "DUT_sha=dc4284d20dcd3f9d1d3ba4abdca3c0e62227a7f83257573e9fc6a6c3bda7d95e -- BYTE-IDENTICAL to RTL-C-0024/25 M13 (only M02 clock_reset_manager changed this round)",
    "BB_TEST_END tb_m13_mailbox_fsm PASS passes=13 fails=0 txns=124; $finish at 21us; sim rc=0",
    "NO REGRESSION: matches the RTL-C-0024 baseline (13/13, 124 txns); M13 cannot have regressed structurally since its RTL is unchanged, and the M02 epoch delta does not touch M13's clk_hipi/clk_sys mailbox path"
  ]
})

findings = [
  {
    "id": "F-CARRY-FF-ARB-SEC-PRIORITY", "severity": "high", "blocking": False,
    "owner": "M01/top (gpgpu_chiplet_top.sv first-fault arbiter)",
    "scope": "out-of-scope-for-this-fix (RESET+EPOCH fix scope is M02 clock_reset_manager only)",
    "title": "FF_ARB_SEC_PRIORITY SVA fires x924 (win_leg=2) — carried latent M01 first-fault-arbiter priority defect, NOT introduced by the epoch fix",
    "count": 924, "aggregated_sim_errors": 8,
    "body": "WP-SYS-E2E-FF-CONSERVATION reports FF_ARB_SEC_PRIORITY status=FAIL x924 (win_leg=2), aggregating to sva_err=8 -> total_errors=8. This is a latent security-priority arbitration defect in the M01 first-fault arbiter inside gpgpu_chiplet_top.sv, byte-identical to RTL-C-0024/25 (that file is NOT touched by RTL-C-0026, whose ONLY delta is rtl/ctrl/clock_reset_manager.sv). It is a SEPARATE documented carried finding; a new rtl-needs-fix will be opened by the coordinator with owner=M01/top. It MUST NOT be attributed to the epoch fix and MUST NOT block the reset+epoch fix-scope verdict. Excluding FF_ARB, the reset+epoch scope shows 0 errors.",
    "evidence_paths": ["designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs/RTL-C-0026-WPSYS-SIM.stdout.log"]
  },
  {
    "id": "F-FIXSCOPE-RESET-EPOCH-PASS", "severity": "info", "blocking": False,
    "owner": "M02/clock_reset_manager",
    "title": "RESET+EPOCH fix-scope PASS at compile-elaborated: WP-SYS reset+epoch markers all PASS, epoch_broadcast_valid now a held level, 4 mutations caught, conservation PASS, M13 no-regression",
    "body": "RTL-C-0026's sole delta (deletion of the unconditional epoch_valid_r<=1'b0, making epoch_broadcast_valid a held level) flips the two RTL-C-0025 failures E2E_COLD_BOOT_EPOCH_VALID (epoch_valid=1 epoch=0x0002) and E2E_DRAIN_CANCEL_RESET_EPOCH_ADVANCED to PASS, with all other reset/boot markers still PASS. slang/verilator changed-file lint clean; integrated-top elaboration rc=0 on gpgpu_chiplet_top; 4 mutations (me1/me2/m1/m6) each CAUGHT with distinct signatures; first-fault conservation L1..L4 PASS; M13 directed 13/13 no-regression on byte-identical M13.",
    "evidence_paths": ["designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs/RTL-C-0026-WPSYS-SIM.stdout.log"]
  },
  {
    "id": "F-CARRY-OPEN-DEBTS", "severity": "medium", "blocking": False,
    "owner": "verification/formal (carried)",
    "title": "Carried-open debts preserved from prior rounds (not re-closed this round; unaffected by the M02 epoch delta)",
    "body": "OPEN debts carried forward unchanged: G_BIND (per-index bind lemma open, gate12), P4_CREDIT (typed formal debt, true-but-0-CEX-to-depth), A_NO_MW2 / A_NO_MW4 (typed formal debt, 0-CEX-to-depth), MR1 (benign-by-design mutation), coverage 90/80/70 tiered signoff still unclosed (toggle gap, ARCH-DEC-0007 policy), VERI-1216 (formal WCOMPLETION harness dead-code, verification-owned). None are in the RTL-C-0026 reset+epoch fix scope; the M02 clock_reset_manager delta does not touch the DRAM datapath, first-fault envelope, or M13 CDC.",
    "evidence_paths": ["designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs/RTL-C-0026-WPSYS-SIM.stdout.log"]
  },
  {
    "id": "F-FORMAL-NOT-RUN-THIS-ROUND", "severity": "info", "blocking": False,
    "owner": "verification/formal (carried)",
    "title": "JasperGold formal NOT run this round -> reset liveness/safety (VERI-1216) remains the carried closure path; dynamically covered by WP-SYS + mutation kills",
    "body": "No JasperGold FPV was executed for RTL-C-0026 (this is a static-evidence finalize round; profile.superlint=disabled, release_claim=compile-only, floor=compile-elaborated). The reset liveness/safety properties (VERI-1216) remain the formal closure path and stay OPEN/carried. For this round the reset+epoch behavior is DYNAMICALLY covered by the WP-SYS E2E sim markers plus the 4-mutation kill suite (me1/me2/m1/m6 each CAUGHT). No formal claim is made or extrapolated.",
    "evidence_paths": ["designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs/RTL-C-0026-WPSYS-SIM.stdout.log"]
  }
]

crossing_inventory = [
  {"signal": "u_req_mbox req_valid_hipi / req_ack (120-bit req mailbox, M13)", "from_clk": "clk_hipi", "to_clk": "clk_sys", "crossing_class": "req/ack handshake", "primitive": "cbb_req_ack_sync:(WIDTH=120)"},
  {"signal": "u_rsp_mbox rsp_valid_sys / rsp_ack (51-bit rsp mailbox, M13)", "from_clk": "clk_sys", "to_clk": "clk_hipi", "crossing_class": "req/ack handshake", "primitive": "cbb_req_ack_sync:(WIDTH=51)"},
  {"signal": "epoch_broadcast_valid / epoch (M02 clock_reset_manager epoch broadcast -- now a HELD level after RTL-C-0026 delta)", "from_clk": "clk_sys", "to_clk": "clk_sys", "crossing_class": "intra-domain held-level broadcast (not a CDC)", "primitive": "held-level register (no re-clear pulse)"},
  {"signal": "multi-domain reset coordination {rst_sys_n,rst_hipi_n,rst_mem_n,rst_gpgpu_n}", "from_clk": "clk_sys", "to_clk": "clk_hipi/clk_mem/clk_gpgpu", "crossing_class": "async reset coordination", "primitive": "cbb_reset_sync per domain"}
]

# ---- overall typed status + evidence_grade (fail-closed MIN) ----
# Fix-scope verdict = PASS at compile-elaborated. FF_ARB is a carried out-of-scope finding
# (blocking=False) so it does NOT drag the overall status to fail. compile_elab passed
# (integrated-top elaborated rc=0) and superlint is disabled per profile.
report = {
  "schema_version": "1.0",
  "artifact_type": "rtl_static_report",
  "design_name": "gpgpu_chiplets",
  "flow_id": "RTL-gpgpu_chiplets-1784195316",
  "run_tag": "RTL-C-0026",
  "stage": "static",
  "worker": "bba-rtl-static",
  "status": "pass",
  "evidence_grade": "compile-elaborated",
  "started_at": "2026-07-23T09:16:00Z",
  "ended_at": "2026-07-23T09:30:00Z",
  "rtl_candidate_id": "RTL-C-0026",
  "attempt": {"stage_attempt": 1, "design_iteration": 0},
  "input_ids": {
    "mas_set_id": "mas-fa77ab3aa8878954ccf5555c",
    "compile_profile_id": "profile-gpgpu-no-uvm",
    "lint_profile_id": "profile-slang-verilator",
    "work_package_id": "WP-RESET-EPOCH-RTL-C-0026"
  },
  "outputs": [
    {"path": "designs/gpgpu_chiplets/rtl/reports/rtl_static_report.json", "sha256": "0"*64}
  ],
  "inputs": [
    {"path": "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0026/src/rtl/ctrl/clock_reset_manager.sv",
     "sha256": "b0a560aec588d9eb346b3ce64f41af311e23652c0fcd86ee50a234a01ffc422c"},
    {"path": "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0026/src/rtl/ctrl/hipi_ctrl_cdc_bridge.sv",
     "sha256": "dc4284d20dcd3f9d1d3ba4abdca3c0e62227a7f83257573e9fc6a6c3bda7d95e"}
  ],
  "findings": findings,
  "decision_trace_id": None,
  "failure": {"class": None, "code": None, "owner": None},
  "change_request": None,
  "lesson_candidates": [
    {"kind": "pitfall",
     "title": "count[N:0]==THRESHOLD held-vs-pulse: RTL-C-0026 shows deleting an unconditional epoch_valid_r<=0 pulse-clear (making epoch_broadcast_valid a held level) is the correct fix; the me1 mutation (re-inserting the pulse-clear) is the discriminating kill",
     "evidence_paths": ["designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs/RTL-C-0026-MUT-me1-SIM.stdout.log"],
     "candidate_scope": "bba-rtl-static"},
    {"kind": "pitfall",
     "title": "A WP-SYS TB can carry a stale embedded candidate= label (RTL-C-0024) while the compiled DUT bytes are the current sealed candidate; bind provenance to the compiled source sha (clock_reset_manager.sv=b0a560ae), never the TB's printed label",
     "evidence_paths": ["designs/gpgpu_chiplets/rtl/reports/static_RTL-C-0026/job_logs/job_logs/RTL-C-0026-WPSYS-SIM.stdout.log"],
     "candidate_scope": "bba-rtl-static"}
  ],
  "static_status": {"compile_elab": "pass", "superlint": "not_run", "blocking_findings": 0},
  "elaborated_top": "gpgpu_chiplet_top",
  "tool_evidence": tool_evidence,
  "crossing_inventory": crossing_inventory
}

import jsonschema
schema = json.loads(SCHEMA.read_text())
jsonschema.Draft7Validator(schema).validate(report)
OUT.write_text(json.dumps(report, indent=2, ensure_ascii=False))
print("VALID + WRITTEN:", OUT)
print("status=%s evidence_grade=%s tool_evidence_entries=%d findings=%d crossings=%d" % (
  report["status"], report["evidence_grade"], len(tool_evidence), len(findings), len(crossing_inventory)))
