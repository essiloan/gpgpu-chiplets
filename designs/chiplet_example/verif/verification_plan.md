# Verification Plan — chiplet
Generated: 2026-07-08 (gen_plan_20260708_095318.py)
Source seed: `designs/chiplet/mas/verif_plan_seed.md`
Source MAS:  `designs/chiplet/mas/mas.json`
Tops: chiplet_top, memory_chiplet_top
Interfaces declared: 

---
## Functional Coverage Groups
Each covergroup is named per `.claude/skills/bb-create-verif-plan/references/coverage_naming.md` (`<module>_<feature>_cg`). Frozen modules (GPU.sv, DRAM_AXI_VIP.sv) are out of scope for line/branch coverage but in scope for protocol-level functional bins.
| Covergroup | Module | Bins / Aspect |
|---|---|---|
| `boot_fsm_state_cg` | control_plane_master | S0..S8 states + illegal-state recovery |
| `link_state_cg` | hipi_link_layer | DOWN / TRAINING / READY / DEGRADED / ERROR |
| `source_id_table_alloc_cg` | source_id_table | F2a hash / F2b match / full-scan retry / FULL_BACKPRESSURE |
| `outstanding_tracker_cg` | outstanding_tracker | IDLE / TRACK / TIMEOUT / POISON_PUSH / RELEASE |
| `bridge_main_fsm_cg` | memory_d2d_bridge | per-entry state: E_IDLE/E_ADDR/E_AW_WAIT/E_AR_WAIT/E_D_READY/E_POISON |
| `bridge_backpressure_cg` | memory_d2d_bridge | bridge_full_comb / trk_full / link_state_ready / fatal_block |
| `axi_size_translation_cg` | bridge_pkg | tl_size_to_axi_size(): 0 / 4 / 7 / >7-saturate+irq |
| `axi_burst_reshape_cg` | axi_burst_reshape | len=7,size=4 <-> len=0,size=7 both directions; r_last/w_last |
| `addr_decode_48to28_cg` | addr_decode_48to28 | in-window / out-of-window (SECURITY_FAULT) |
| `hipi_protocol_flit_cg` | hipi_protocol_layer | AW/W/B/AR/R channel-tagged flits (5 bins) |
| `hipi_paif_cg` | hipi_logic_phy | PAIF pipeline stages 0..PAIF_PIPE_STAGES-1 |
| `hipi_rx_hold_cg` | hipi_elec_phy_model | rx_hold_valid_q set / drain / no-flit-loss invariant |
| `debug_trace_cg` | debug_dfx_plane | TRACE_CTRL enable / spike_info_pc / vaddr / irq_linkage |
| `irq_aggregator_cg` | control_plane_master | irq_link_fatal / irq_link_degraded / irq_bridge_error / irq_mem_ecc / irq_security_fault |
| `error_status_sticky_cg` | bridge_error_mapper | BRIDGE_ERROR_STATUS[4:0] sticky W1C bits incl. SECURITY_FAULT |
| `dram_axi_vip_protocol_cg` | DRAM_AXI_VIP (frozen) | AW/W/B/AR/R 5 channels hit; partial-write strb coverage |

## Code Coverage Targets
Per Babel PIPELINE_GATE policy: line == 100%, branch >= 95%, toggle >= 90% on the 25 non-frozen RTL modules. Frozen modules (gpgpu/**, dram/DRAM_AXI_VIP.sv) are black-box and excluded from code coverage; they remain in functional coverage via the protocol-level covergroups above.
| Type | Target | Scope |
|---|---|---|
| Line | 100% | 25 non-frozen RTL modules in `rtl/file_list.f` |
| Branch | >= 95% | same scope; ifelse / case arms |
| Toggle | >= 90% | same scope; all RTL FFs and IOs (excluding clocks/resets) |
| FSM | 100% | boot_fsm / hipi_link_fsm / bridge per-entry FSM / source_id_table FSM |
| Functional | 100% | all L0-L4 cover points in `verif_plan_seed.md` |

## Functional Test Points
FTP-NNN identifiers below are 1:1 mapped from the seed's L0-L4 enumeration. Required coverage items called out in the verification handoff task are listed in **bold** and marked `REQ`.
| FTP | Seed ID | REQ | Description | Target |
|---|---|---|---|---|
| FTP-001 | L0-M01-001 |  | boot_fsm S0→S8 sequential transitions | control_plane_master |
| FTP-002 | L0-M01-002 |  | data plane gating: tl_a_ready==0 during S0..S6 | control_plane_master |
| FTP-003 | L0-M01-003 |  | irq_aggregator sticky + mask behavior | control_plane_master |
| FTP-004 | L0-M01-004 |  | io_cycle_cnt counts correctly under core_clk (E-02) | control_plane_master |
| FTP-005 | L0-M01-005 |  | io_icache_invalidate CSR trigger (E-03) | control_plane_master |
| FTP-006 | L0-M03-001 |  | source_id_table alloc full → backpressure | source_id_table |
| FTP-007 | L0-M03-002 |  | addr_window_remap base+offset; OOB → BRIDGE_DECODE error | addr_window_remap |
| FTP-008 | L0-M03-003 |  | width_adapter 1024b→8×128b; 128b mask → 8×16b strb | width_adapter_1024_128 |
| FTP-009 | L0-M03-004 |  | timeout → sticky BRIDGE_TIMEOUT + irq + poison D beat | outstanding_tracker |
| FTP-010 | L0-M03-005 | REQ | 32 outstanding (REQ: L0-M03-005) | memory_d2d_bridge |
| FTP-011 | L0-M03-006 | REQ | spike_info_pc/vaddr → debug trace (REQ: debug_trace_spike_info) | debug_dfx_plane |
| FTP-012 | L0-M03-007 |  | axi_size_translation tl_size_to_axi_size() boundary | bridge_pkg |
| FTP-013 | L0-M03-008 | REQ | 33rd request backpressure within 1 cycle (REQ) | memory_d2d_bridge |
| FTP-014 | L0-M03-010 |  | source_table_timing_breakup F2a+F2b two-stage pipeline | source_id_table |
| FTP-015 | L0-M03-011 |  | frozen GPU ignores tl_d_param[0] (COV-05) | chiplet_top |
| FTP-016 | L0-M03-012 |  | bridge_fatal_error_policy sticky+irq+tl_a_ready≤4cyc+halt | memory_d2d_bridge |
| FTP-017 | L0-M04-001 |  | protocol_loopback (CSR-driven TX→RX) | hipi_protocol_layer |
| FTP-018 | L0-M04-002 |  | remote_loopback (memory-side RX→TX) | hipi_endpoint_compute/memory |
| FTP-019 | L0-M04-003 |  | CRC-9 single/double-bit error injection → ARQ replay | hipi_link_layer |
| FTP-020 | L0-M04-004 |  | ECC-10 single/double-bit error injection | hipi_link_layer |
| FTP-021 | L0-M04-005 |  | ARQ replay buffer drop → retransmit | hipi_link_layer |
| FTP-022 | L0-M04-006 |  | U0/U1/U2 low-power entry/exit | hipi_link_layer |
| FTP-023 | L0-M04-007 |  | LINK_STATE 5-state transitions | hipi_link_layer |
| FTP-024 | L0-M05-001 |  | lane reversal / repair | hipi_elec_phy_model |
| FTP-025 | L0-M05-002 |  | scramble/descramble per spec | hipi_elec_phy_model |
| FTP-026 | L0-M05-003 |  | deskew convergence | hipi_elec_phy_model |
| FTP-027 | L0-M12-001 |  | M12a axi_burst_reshape burst contract (FEAS-01) | axi_burst_reshape |
| FTP-028 | L0-M12-002 |  | addr_decode_48to28 OOB error (C-02) | addr_decode_48to28 |
| FTP-029 | L0-M12-003 |  | cfg_read/write_latency effect | memory_proxy_model |
| FTP-030 | L0-M12-004 |  | thermal throttle per cfg_thermal_throttle_pct | memory_proxy_model |
| FTP-031 | L0-M12-005 |  | ECC single-bit corrected / double-bit fatal | memory_proxy_model |
| FTP-032 | L0-M12-006 |  | burst_contract_match: len=7,size=4 <-> len=0,size=7 | axi_burst_reshape |
| FTP-033 | L0-M13-001 |  | DRAM_AXI_VIP 100% byte-level RAW + partial write | DRAM_AXI_VIP (frozen) |
| FTP-034 | L0-M13-002 |  | DRAM_AXI_VIP burst_max=256 behavior | DRAM_AXI_VIP (frozen) |
| FTP-035 | L0-M13-003 |  | DRAM_AXI_VIP error_inject ppm behavior | DRAM_AXI_VIP (frozen) |
| FTP-036 | L1-001 |  | GPU + bridge integration: A channel → source/ID alloc | L1 |
| FTP-037 | L1-002 |  | bridge + hipi_endpoint_compute: AXI5 → HIPI → PAIF | L1 |
| FTP-038 | L1-003 |  | hipi_endpoint_memory + memory_proxy_model: HIPI → AXI4 → VIP | L1 |
| FTP-039 | L1-004 |  | control_plane_master drives full boot FSM sequence | L1 |
| FTP-040 | L2-001 |  | protocol loopback (compute TX→RX) | L2 |
| FTP-041 | L2-002 |  | remote loopback (memory RX→TX) | L2 |
| FTP-042 | L2-003 |  | full link training + READY | L2 |
| FTP-043 | L2-004 |  | link down injection → DEGRADED/ERROR + data plane gating | L2 |
| FTP-044 | L3-001 |  | aligned 128B read stream >= 128 GB/s | L3 |
| FTP-045 | L3-002 |  | aligned 128B write stream bandwidth | L3 |
| FTP-046 | L3-003 |  | mixed IFetch + data stream bridge utilization >= 60% (AMB-01) | L3 |
| FTP-047 | L3-004 |  | DRAM read/write 100% byte-level correctness (scoreboard L0-L3) | L3 |
| FTP-048 | L3-005 |  | bridge TIMEOUT → sticky + poison D beat | L3 |
| FTP-049 | L3-006 | REQ | bridge_utilization_mixed ≥60% sustained 3 seeds (REQ mix per §L3-006) | L3 |
| FTP-050 | L3-007 |  | no_silent_success_on_bridge_error per category | L3 |
| FTP-051 | L4-001 |  | full boot sequence S0..S8 with CSR visibility | L4 |
| FTP-052 | L4-002 |  | reset injection at random points (boot_fsm / link / AXI) | L4 |
| FTP-053 | L4-003 |  | data plane gating under link down (≤4 cyc FEAS-05) | L4 |
| FTP-054 | L4-004 |  | irq_* aggregation incl. irq_security_fault (Fix 5b) | L4 |
| FTP-055 | L4-007 | REQ | link_down_quiesce (REQ): source_id freeze ≤1cyc, tl_a_ready ≤4cyc, per-category disposition | L4 |
| FTP-056 | L4-008 |  | security_fault_on_window_violation (CON-06 CLOSED) | L4 |
| FTP-057 | axi_aw_ar_valid_smoke | REQ | axi_aw_valid / axi_ar_valid assert on pending owner (iter3 fix) | memory_d2d_bridge |
| FTP-058 | tl_d_valid_backpressure_hold | REQ | tl_d_valid held until (tl_d_valid && tl_d_ready); no D-beat loss | memory_d2d_bridge |
| FTP-059 | full_e2e_write_read_over_hipi | REQ | compute-side TL A → HIPI tunnel → memory_chiplet_top → DRAM_AXI_VIP → D return | L3 |
| FTP-060 | timeout_poison_source_size_match | REQ | poison D beat carries original tl_source/tl_size (8-deep queue) | outstanding_tracker |
| FTP-061 | hipi_rx_backpressure_no_flit_loss | REQ | cpif_rx_valid held until cpif_rx_ready; no flit loss under BP | hipi_elec_phy_model |
| FTP-062 | dram_axi_vip_compile_wrapper | REQ | DRAM_AXI_VIP.sv compiles under verilator via wrapper (parse-mode relax) | DRAM_AXI_VIP (frozen) |

## Corner Cases
- 32 slots filled exactly, 33rd request fired same cycle as a D beat release (race)
- Multi-entry timeout: all 32 entries saturate TIMEOUT_CYCLES in close succession → 8-deep poison queue serialization
- cpif_rx_ready=0 held for >1 frame boundary; rx_hold_valid_q stays asserted (no-flit-loss invariant)
- link_state_ready drops mid-flight: in-flight transactions dispositioned per §5.8 (decode/timeout/link/ecc/security)
- tl_a_size = 0, 4, 7, 8, 15 boundary inputs to tl_size_to_axi_size()
- Width adapter mid-burst stall: aw_valid held while 8×128b beats drain one-per-cycle
- Bridge full + link fatal asserted in same cycle: tl_a_ready must drop within 1 cycle (bridge_full_comb) and 4 cycles (link fatal gate)
- JTAG TAP loopback concurrent with CSR host access
- Reset deasserted mid-AXI-burst (X-propagation check)
- Source ID = 0xFFFF (max), 0x0000 (min), and a hash-collision triplet forcing full-scan retry
- WIN_BASE / WIN_LIMIT boundary: tl_a_address exactly WIN_BASE, WIN_BASE+WIN_LIMIT-1, +0, +1
- DRAM_AXI_VIP partial-write mask = 0 (no-op), all-ones (full overwrite), alternating bytes

## Random Constraints
Constrained-random strategy targeting the bridge / endpoint traffic mix defined in L3-006. Each test runs with 3 distinct seeds (DRV_SEED) and the gate requires all 3 to pass.
| Constraint | Range / Distribution |
|---|---|
| `tl_a_opcode` | 70% Get (read), 25% PutPartialData (write), 5% PutFullData |
| `tl_a_size`   | 50% 5 (32B IFetch), 50% 7 (128B cache line) |
| `tl_a_source[15:0]` | uniform over 16-bit source ID space |
| `tl_a_address` | 50% in [0x0, 0x1000_0000), 50% in [0x1000_0000, 0x2000_0000) |
| `tl_a_ready_drop_prob` | 0% baseline; 10% stress variant |
| `tl_d_ready_drop_prob` | 0% baseline; 20% stress variant (validates iter3 tl_d_valid hold) |
| `cpif_rx_ready_drop_prob` | 0% baseline; 30% stress variant (validates no-flit-loss) |
| `cfg_thermal_throttle_pct` | 0 baseline; 25 stress |
| `link_down_inject_at` | never baseline; random cycle in [1000, 9000) for L4-007 |

## Test Case List
Each test case names a `tb/<name>.sv` or `tb/<name>.py` file produced by `bb-generate-tb`. REQ rows are mandatory for the ready-for-synth gate.
| Test Name | FTPs Covered | REQ | TB File |
|---|---|---|---|
| `tb_boot_fsm_seq` | FTP-001..005, 051 |  | tb/tb_boot_fsm_seq.sv |
| `tb_source_id_table_alloc` | FTP-006, 014 |  | tb/tb_source_id_table_alloc.sv |
| `tb_bridge_32_outstanding` | FTP-010, 013, 057, 058 | REQ | tb/tb_bridge_32_outstanding.sv |
| `tb_axi_size_translation` | FTP-012 |  | tb/tb_axi_size_translation.sv |
| `tb_axi_burst_reshape` | FTP-027, 032 |  | tb/tb_axi_burst_reshape.sv |
| `tb_addr_decode_oob` | FTP-007, 028, 056 |  | tb/tb_addr_decode_oob.sv |
| `tb_timeout_poison_match` | FTP-009, 048, 060 | REQ | tb/tb_timeout_poison_match.sv |
| `tb_bridge_fatal_policy` | FTP-016, 050 |  | tb/tb_bridge_fatal_policy.sv |
| `tb_hipi_protocol_loopback` | FTP-017, 018, 040, 041 |  | tb/tb_hipi_protocol_loopback.sv |
| `tb_hipi_crc_ecc_arq` | FTP-019, 020, 021 |  | tb/tb_hipi_crc_ecc_arq.sv |
| `tb_hipi_link_state` | FTP-022, 023, 042, 043 |  | tb/tb_hipi_link_state.sv |
| `tb_hipi_rx_backpressure` | FTP-061 | REQ | tb/tb_hipi_rx_backpressure.sv |
| `tb_debug_trace_spike` | FTP-011 | REQ | tb/tb_debug_trace_spike.sv |
| `tb_full_e2e_write_read` | FTP-044, 045, 047, 059, 062 | REQ | tb/tb_full_e2e_write_read.sv |
| `tb_bridge_utilization_mixed` | FTP-046, 049 |  | tb/tb_bridge_utilization_mixed.sv |
| `tb_link_down_quiesce` | FTP-053, 054, 055 | REQ | tb/tb_link_down_quiesce.sv |
| `tb_dram_axi_vip_wrapper_smoke` | FTP-033, 034, 035, 062 | REQ | tb/tb_dram_axi_vip_wrapper_smoke.sv |

---

## Sign-off Criteria
- [ ] functional_coverage == 100% (all 62 FTPs + covergroup bins)
- [ ] code_coverage.line == 100% on 25 non-frozen modules
- [ ] code_coverage.branch >= 95%
- [ ] code_coverage.toggle >= 90%
- [ ] All REQ test cases pass under 3 random seeds
- [ ] No SVA / runtime assertion failures
