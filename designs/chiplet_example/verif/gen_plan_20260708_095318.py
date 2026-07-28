#!/usr/bin/env python3
"""Render the chiplet verification plan from the MAS seed.

Consumes:
  - designs/chiplet/mas/verif_plan_seed.md  (L0-L4 cover points)
  - designs/chiplet/mas/mas.json            (interfaces, FSM list)

Produces:
  - designs/chiplet/verif/verification_plan.md  (6 required sections)

The seed file is authoritative for the L0-L4 coverage points; this script
folds those points into the canonical 6-section layout required by
`bb-create-verif-plan` / `parse_plan.py`.
"""
import json
import os
import sys
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
SEED = REPO / "designs/chiplet/mas/verif_plan_seed.md"
MAS  = REPO / "designs/chiplet/mas/mas.json"
OUT  = REPO / "designs/chiplet/verif/verification_plan.md"


def render() -> str:
    seed = SEED.read_text()
    mas  = json.loads(MAS.read_text())

    top = mas.get("top_module", "chiplet_top")
    sec = mas.get("secondary_tops", [])
    tops = ", ".join([top] + sec)
    ifs  = mas.get("interfaces", [])
    if_names = [i.get("module", "?") for i in ifs]

    date = datetime.utcnow().strftime("%Y-%m-%d")

    md = []
    md.append(f"# Verification Plan — chiplet\n")
    md.append(f"Generated: {date} (gen_plan_20260708_095318.py)\n")
    md.append(f"Source seed: `designs/chiplet/mas/verif_plan_seed.md`\n")
    md.append(f"Source MAS:  `designs/chiplet/mas/mas.json`\n")
    md.append(f"Tops: {tops}\n")
    md.append(f"Interfaces declared: {', '.join(if_names)}\n")
    md.append("\n---\n")

    # ---- Section 1: Functional Coverage Groups ----
    md.append("## Functional Coverage Groups\n")
    md.append(
        "Each covergroup is named per `.claude/skills/bb-create-verif-plan/references/coverage_naming.md` "
        "(`<module>_<feature>_cg`). Frozen modules (GPU.sv, DRAM_AXI_VIP.sv) are out of scope for "
        "line/branch coverage but in scope for protocol-level functional bins.\n"
    )
    cgs = [
        ("boot_fsm_state_cg",         "control_plane_master", "S0..S8 states + illegal-state recovery"),
        ("link_state_cg",             "hipi_link_layer",      "DOWN / TRAINING / READY / DEGRADED / ERROR"),
        ("source_id_table_alloc_cg",  "source_id_table",      "F2a hash / F2b match / full-scan retry / FULL_BACKPRESSURE"),
        ("outstanding_tracker_cg",    "outstanding_tracker",  "IDLE / TRACK / TIMEOUT / POISON_PUSH / RELEASE"),
        ("bridge_main_fsm_cg",        "memory_d2d_bridge",    "per-entry state: E_IDLE/E_ADDR/E_AW_WAIT/E_AR_WAIT/E_D_READY/E_POISON"),
        ("bridge_backpressure_cg",    "memory_d2d_bridge",    "bridge_full_comb / trk_full / link_state_ready / fatal_block"),
        ("axi_size_translation_cg",   "bridge_pkg",           "tl_size_to_axi_size(): 0 / 4 / 7 / >7-saturate+irq"),
        ("axi_burst_reshape_cg",      "axi_burst_reshape",    "len=7,size=4 <-> len=0,size=7 both directions; r_last/w_last"),
        ("addr_decode_48to28_cg",     "addr_decode_48to28",   "in-window / out-of-window (SECURITY_FAULT)"),
        ("hipi_protocol_flit_cg",     "hipi_protocol_layer",  "AW/W/B/AR/R channel-tagged flits (5 bins)"),
        ("hipi_paif_cg",              "hipi_logic_phy",       "PAIF pipeline stages 0..PAIF_PIPE_STAGES-1"),
        ("hipi_rx_hold_cg",           "hipi_elec_phy_model",  "rx_hold_valid_q set / drain / no-flit-loss invariant"),
        ("debug_trace_cg",            "debug_dfx_plane",      "TRACE_CTRL enable / spike_info_pc / vaddr / irq_linkage"),
        ("irq_aggregator_cg",         "control_plane_master", "irq_link_fatal / irq_link_degraded / irq_bridge_error / irq_mem_ecc / irq_security_fault"),
        ("error_status_sticky_cg",    "bridge_error_mapper",  "BRIDGE_ERROR_STATUS[4:0] sticky W1C bits incl. SECURITY_FAULT"),
        ("dram_axi_vip_protocol_cg",  "DRAM_AXI_VIP (frozen)", "AW/W/B/AR/R 5 channels hit; partial-write strb coverage"),
    ]
    md.append("| Covergroup | Module | Bins / Aspect |\n|---|---|---|\n")
    for n, m, b in cgs:
        md.append(f"| `{n}` | {m} | {b} |\n")
    md.append("\n")

    # ---- Section 2: Code Coverage Targets ----
    md.append("## Code Coverage Targets\n")
    md.append(
        "Per Babel PIPELINE_GATE policy: line == 100%, branch >= 95%, toggle >= 90% on "
        "the 25 non-frozen RTL modules. Frozen modules (gpgpu/**, dram/DRAM_AXI_VIP.sv) are "
        "black-box and excluded from code coverage; they remain in functional coverage "
        "via the protocol-level covergroups above.\n"
    )
    md.append("| Type | Target | Scope |\n|---|---|---|\n")
    md.append("| Line | 100% | 25 non-frozen RTL modules in `rtl/file_list.f` |\n")
    md.append("| Branch | >= 95% | same scope; ifelse / case arms |\n")
    md.append("| Toggle | >= 90% | same scope; all RTL FFs and IOs (excluding clocks/resets) |\n")
    md.append("| FSM | 100% | boot_fsm / hipi_link_fsm / bridge per-entry FSM / source_id_table FSM |\n")
    md.append("| Functional | 100% | all L0-L4 cover points in `verif_plan_seed.md` |\n")
    md.append("\n")

    # ---- Section 3: Functional Test Points ----
    md.append("## Functional Test Points\n")
    md.append("FTP-NNN identifiers below are 1:1 mapped from the seed's L0-L4 enumeration. "
              "Required coverage items called out in the verification handoff task are listed "
              "in **bold** and marked `REQ`.\n")
    ftps = [
        # (FTP, seed_id, req?, description, target module/level)
        ("FTP-001", "L0-M01-001", False, "boot_fsm S0→S8 sequential transitions", "control_plane_master"),
        ("FTP-002", "L0-M01-002", False, "data plane gating: tl_a_ready==0 during S0..S6", "control_plane_master"),
        ("FTP-003", "L0-M01-003", False, "irq_aggregator sticky + mask behavior", "control_plane_master"),
        ("FTP-004", "L0-M01-004", False, "io_cycle_cnt counts correctly under core_clk (E-02)", "control_plane_master"),
        ("FTP-005", "L0-M01-005", False, "io_icache_invalidate CSR trigger (E-03)", "control_plane_master"),
        ("FTP-006", "L0-M03-001", False, "source_id_table alloc full → backpressure", "source_id_table"),
        ("FTP-007", "L0-M03-002", False, "addr_window_remap base+offset; OOB → BRIDGE_DECODE error", "addr_window_remap"),
        ("FTP-008", "L0-M03-003", False, "width_adapter 1024b→8×128b; 128b mask → 8×16b strb", "width_adapter_1024_128"),
        ("FTP-009", "L0-M03-004", False, "timeout → sticky BRIDGE_TIMEOUT + irq + poison D beat", "outstanding_tracker"),
        ("FTP-010", "L0-M03-005", True,  "32 outstanding (REQ: L0-M03-005)", "memory_d2d_bridge"),
        ("FTP-011", "L0-M03-006", True,  "spike_info_pc/vaddr → debug trace (REQ: debug_trace_spike_info)", "debug_dfx_plane"),
        ("FTP-012", "L0-M03-007", False, "axi_size_translation tl_size_to_axi_size() boundary", "bridge_pkg"),
        ("FTP-013", "L0-M03-008", True,  "33rd request backpressure within 1 cycle (REQ)", "memory_d2d_bridge"),
        ("FTP-014", "L0-M03-010", False, "source_table_timing_breakup F2a+F2b two-stage pipeline", "source_id_table"),
        ("FTP-015", "L0-M03-011", False, "frozen GPU ignores tl_d_param[0] (COV-05)", "chiplet_top"),
        ("FTP-016", "L0-M03-012", False, "bridge_fatal_error_policy sticky+irq+tl_a_ready≤4cyc+halt", "memory_d2d_bridge"),
        ("FTP-017", "L0-M04-001", False, "protocol_loopback (CSR-driven TX→RX)", "hipi_protocol_layer"),
        ("FTP-018", "L0-M04-002", False, "remote_loopback (memory-side RX→TX)", "hipi_endpoint_compute/memory"),
        ("FTP-019", "L0-M04-003", False, "CRC-9 single/double-bit error injection → ARQ replay", "hipi_link_layer"),
        ("FTP-020", "L0-M04-004", False, "ECC-10 single/double-bit error injection", "hipi_link_layer"),
        ("FTP-021", "L0-M04-005", False, "ARQ replay buffer drop → retransmit", "hipi_link_layer"),
        ("FTP-022", "L0-M04-006", False, "U0/U1/U2 low-power entry/exit", "hipi_link_layer"),
        ("FTP-023", "L0-M04-007", False, "LINK_STATE 5-state transitions", "hipi_link_layer"),
        ("FTP-024", "L0-M05-001", False, "lane reversal / repair", "hipi_elec_phy_model"),
        ("FTP-025", "L0-M05-002", False, "scramble/descramble per spec", "hipi_elec_phy_model"),
        ("FTP-026", "L0-M05-003", False, "deskew convergence", "hipi_elec_phy_model"),
        ("FTP-027", "L0-M12-001", False, "M12a axi_burst_reshape burst contract (FEAS-01)", "axi_burst_reshape"),
        ("FTP-028", "L0-M12-002", False, "addr_decode_48to28 OOB error (C-02)", "addr_decode_48to28"),
        ("FTP-029", "L0-M12-003", False, "cfg_read/write_latency effect", "memory_proxy_model"),
        ("FTP-030", "L0-M12-004", False, "thermal throttle per cfg_thermal_throttle_pct", "memory_proxy_model"),
        ("FTP-031", "L0-M12-005", False, "ECC single-bit corrected / double-bit fatal", "memory_proxy_model"),
        ("FTP-032", "L0-M12-006", False, "burst_contract_match: len=7,size=4 <-> len=0,size=7", "axi_burst_reshape"),
        ("FTP-033", "L0-M13-001", False, "DRAM_AXI_VIP 100% byte-level RAW + partial write", "DRAM_AXI_VIP (frozen)"),
        ("FTP-034", "L0-M13-002", False, "DRAM_AXI_VIP burst_max=256 behavior", "DRAM_AXI_VIP (frozen)"),
        ("FTP-035", "L0-M13-003", False, "DRAM_AXI_VIP error_inject ppm behavior", "DRAM_AXI_VIP (frozen)"),
        ("FTP-036", "L1-001", False, "GPU + bridge integration: A channel → source/ID alloc", "L1"),
        ("FTP-037", "L1-002", False, "bridge + hipi_endpoint_compute: AXI5 → HIPI → PAIF", "L1"),
        ("FTP-038", "L1-003", False, "hipi_endpoint_memory + memory_proxy_model: HIPI → AXI4 → VIP", "L1"),
        ("FTP-039", "L1-004", False, "control_plane_master drives full boot FSM sequence", "L1"),
        ("FTP-040", "L2-001", False, "protocol loopback (compute TX→RX)", "L2"),
        ("FTP-041", "L2-002", False, "remote loopback (memory RX→TX)", "L2"),
        ("FTP-042", "L2-003", False, "full link training + READY", "L2"),
        ("FTP-043", "L2-004", False, "link down injection → DEGRADED/ERROR + data plane gating", "L2"),
        ("FTP-044", "L3-001", False, "aligned 128B read stream >= 128 GB/s", "L3"),
        ("FTP-045", "L3-002", False, "aligned 128B write stream bandwidth", "L3"),
        ("FTP-046", "L3-003", False, "mixed IFetch + data stream bridge utilization >= 60% (AMB-01)", "L3"),
        ("FTP-047", "L3-004", False, "DRAM read/write 100% byte-level correctness (scoreboard L0-L3)", "L3"),
        ("FTP-048", "L3-005", False, "bridge TIMEOUT → sticky + poison D beat", "L3"),
        ("FTP-049", "L3-006", True,  "bridge_utilization_mixed ≥60% sustained 3 seeds (REQ mix per §L3-006)", "L3"),
        ("FTP-050", "L3-007", False, "no_silent_success_on_bridge_error per category", "L3"),
        ("FTP-051", "L4-001", False, "full boot sequence S0..S8 with CSR visibility", "L4"),
        ("FTP-052", "L4-002", False, "reset injection at random points (boot_fsm / link / AXI)", "L4"),
        ("FTP-053", "L4-003", False, "data plane gating under link down (≤4 cyc FEAS-05)", "L4"),
        ("FTP-054", "L4-004", False, "irq_* aggregation incl. irq_security_fault (Fix 5b)", "L4"),
        ("FTP-055", "L4-007", True,  "link_down_quiesce (REQ): source_id freeze ≤1cyc, tl_a_ready ≤4cyc, per-category disposition", "L4"),
        ("FTP-056", "L4-008", False, "security_fault_on_window_violation (CON-06 CLOSED)", "L4"),
        # Required coverage items called out explicitly by the verification task:
        ("FTP-057", "axi_aw_ar_valid_smoke",        True,  "axi_aw_valid / axi_ar_valid assert on pending owner (iter3 fix)", "memory_d2d_bridge"),
        ("FTP-058", "tl_d_valid_backpressure_hold", True,  "tl_d_valid held until (tl_d_valid && tl_d_ready); no D-beat loss", "memory_d2d_bridge"),
        ("FTP-059", "full_e2e_write_read_over_hipi",True,  "compute-side TL A → HIPI tunnel → memory_chiplet_top → DRAM_AXI_VIP → D return", "L3"),
        ("FTP-060", "timeout_poison_source_size_match", True, "poison D beat carries original tl_source/tl_size (8-deep queue)", "outstanding_tracker"),
        ("FTP-061", "hipi_rx_backpressure_no_flit_loss", True, "cpif_rx_valid held until cpif_rx_ready; no flit loss under BP", "hipi_elec_phy_model"),
        ("FTP-062", "dram_axi_vip_compile_wrapper", True,  "DRAM_AXI_VIP.sv compiles under verilator via wrapper (parse-mode relax)", "DRAM_AXI_VIP (frozen)"),
    ]
    md.append("| FTP | Seed ID | REQ | Description | Target |\n|---|---|---|---|---|\n")
    for ftp, sid, req, desc, tgt in ftps:
        star = "REQ" if req else ""
        md.append(f"| {ftp} | {sid} | {star} | {desc} | {tgt} |\n")
    md.append("\n")

    # ---- Section 4: Corner Cases ----
    md.append("## Corner Cases\n")
    corners = [
        "32 slots filled exactly, 33rd request fired same cycle as a D beat release (race)",
        "Multi-entry timeout: all 32 entries saturate TIMEOUT_CYCLES in close succession → 8-deep poison queue serialization",
        "cpif_rx_ready=0 held for >1 frame boundary; rx_hold_valid_q stays asserted (no-flit-loss invariant)",
        "link_state_ready drops mid-flight: in-flight transactions dispositioned per §5.8 (decode/timeout/link/ecc/security)",
        "tl_a_size = 0, 4, 7, 8, 15 boundary inputs to tl_size_to_axi_size()",
        "Width adapter mid-burst stall: aw_valid held while 8×128b beats drain one-per-cycle",
        "Bridge full + link fatal asserted in same cycle: tl_a_ready must drop within 1 cycle (bridge_full_comb) and 4 cycles (link fatal gate)",
        "JTAG TAP loopback concurrent with CSR host access",
        "Reset deasserted mid-AXI-burst (X-propagation check)",
        "Source ID = 0xFFFF (max), 0x0000 (min), and a hash-collision triplet forcing full-scan retry",
        "WIN_BASE / WIN_LIMIT boundary: tl_a_address exactly WIN_BASE, WIN_BASE+WIN_LIMIT-1, +0, +1",
        "DRAM_AXI_VIP partial-write mask = 0 (no-op), all-ones (full overwrite), alternating bytes",
    ]
    for c in corners:
        md.append(f"- {c}\n")
    md.append("\n")

    # ---- Section 5: Random Constraints ----
    md.append("## Random Constraints\n")
    md.append(
        "Constrained-random strategy targeting the bridge / endpoint traffic mix defined in "
        "L3-006. Each test runs with 3 distinct seeds (DRV_SEED) and the gate requires all 3 to pass.\n"
    )
    md.append(
        "| Constraint | Range / Distribution |\n|---|---|\n"
        "| `tl_a_opcode` | 70% Get (read), 25% PutPartialData (write), 5% PutFullData |\n"
        "| `tl_a_size`   | 50% 5 (32B IFetch), 50% 7 (128B cache line) |\n"
        "| `tl_a_source[15:0]` | uniform over 16-bit source ID space |\n"
        "| `tl_a_address` | 50% in [0x0, 0x1000_0000), 50% in [0x1000_0000, 0x2000_0000) |\n"
        "| `tl_a_ready_drop_prob` | 0% baseline; 10% stress variant |\n"
        "| `tl_d_ready_drop_prob` | 0% baseline; 20% stress variant (validates iter3 tl_d_valid hold) |\n"
        "| `cpif_rx_ready_drop_prob` | 0% baseline; 30% stress variant (validates no-flit-loss) |\n"
        "| `cfg_thermal_throttle_pct` | 0 baseline; 25 stress |\n"
        "| `link_down_inject_at` | never baseline; random cycle in [1000, 9000) for L4-007 |\n"
    )
    md.append("\n")

    # ---- Section 6: Test Case List ----
    md.append("## Test Case List\n")
    md.append(
        "Each test case names a `tb/<name>.sv` or `tb/<name>.py` file produced by `bb-generate-tb`. "
        "REQ rows are mandatory for the ready-for-synth gate.\n"
    )
    md.append("| Test Name | FTPs Covered | REQ | TB File |\n|---|---|---|---|\n")
    cases = [
        ("tb_boot_fsm_seq",               "FTP-001..005, 051",                  False, "tb/tb_boot_fsm_seq.sv"),
        ("tb_source_id_table_alloc",      "FTP-006, 014",                       False, "tb/tb_source_id_table_alloc.sv"),
        ("tb_bridge_32_outstanding",      "FTP-010, 013, 057, 058",             True,  "tb/tb_bridge_32_outstanding.sv"),
        ("tb_axi_size_translation",       "FTP-012",                            False, "tb/tb_axi_size_translation.sv"),
        ("tb_axi_burst_reshape",          "FTP-027, 032",                       False, "tb/tb_axi_burst_reshape.sv"),
        ("tb_addr_decode_oob",            "FTP-007, 028, 056",                  False, "tb/tb_addr_decode_oob.sv"),
        ("tb_timeout_poison_match",       "FTP-009, 048, 060",                  True,  "tb/tb_timeout_poison_match.sv"),
        ("tb_bridge_fatal_policy",        "FTP-016, 050",                       False, "tb/tb_bridge_fatal_policy.sv"),
        ("tb_hipi_protocol_loopback",     "FTP-017, 018, 040, 041",             False, "tb/tb_hipi_protocol_loopback.sv"),
        ("tb_hipi_crc_ecc_arq",           "FTP-019, 020, 021",                  False, "tb/tb_hipi_crc_ecc_arq.sv"),
        ("tb_hipi_link_state",            "FTP-022, 023, 042, 043",             False, "tb/tb_hipi_link_state.sv"),
        ("tb_hipi_rx_backpressure",       "FTP-061",                            True,  "tb/tb_hipi_rx_backpressure.sv"),
        ("tb_debug_trace_spike",          "FTP-011",                            True,  "tb/tb_debug_trace_spike.sv"),
        ("tb_full_e2e_write_read",        "FTP-044, 045, 047, 059, 062",        True,  "tb/tb_full_e2e_write_read.sv"),
        ("tb_bridge_utilization_mixed",   "FTP-046, 049",                       False, "tb/tb_bridge_utilization_mixed.sv"),
        ("tb_link_down_quiesce",          "FTP-053, 054, 055",                  True,  "tb/tb_link_down_quiesce.sv"),
        ("tb_dram_axi_vip_wrapper_smoke", "FTP-033, 034, 035, 062",             True,  "tb/tb_dram_axi_vip_wrapper_smoke.sv"),
    ]
    for name, ftps_c, req, f in cases:
        star = "REQ" if req else ""
        md.append(f"| `{name}` | {ftps_c} | {star} | {f} |\n")
    md.append("\n---\n")
    md.append("\n## Sign-off Criteria\n")
    md.append("- [ ] functional_coverage == 100% (all 62 FTPs + covergroup bins)\n")
    md.append("- [ ] code_coverage.line == 100% on 25 non-frozen modules\n")
    md.append("- [ ] code_coverage.branch >= 95%\n")
    md.append("- [ ] code_coverage.toggle >= 90%\n")
    md.append("- [ ] All REQ test cases pass under 3 random seeds\n")
    md.append("- [ ] No SVA / runtime assertion failures\n")

    return "".join(md)


if __name__ == "__main__":
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(render())
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes)", file=sys.stderr)
