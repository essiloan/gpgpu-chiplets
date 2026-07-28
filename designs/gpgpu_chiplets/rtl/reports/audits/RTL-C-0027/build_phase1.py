#!/usr/bin/env python3
"""Build the Phase-1 adjudication findings[] + normative M01 port/connection map, then merge
into phase1_adjudication.json. Deterministic; data is the human-verified adjudication."""
import json, hashlib

BASE = "/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/audits/RTL-C-0027"
OUT = f"{BASE}/phase1_adjudication.json"

# ── 24 adjudications. class ∈ INTERPRET|REVISE|RTL_FIX|EVIDENCE_DEFERRED ──
F = [
 {"id":"RTLDEF-M01-004","sev":"P1","cls":"REVISE",
  "authority":"m01_contract (top ports) + m04_contract (strap/manifest) + clock_reset_contract (UD-003)",
  "rationale":"Split: (a) lifecycle strap — M01's 16-port contract has NO top strap pin, so where the POR strap enters M01 is UNSPECIFIED (REVISE: add top strap pin + source). (b) profile/compat tied true contradicts real m04 compat_pass/hipi_profile_match/manifest_*match inputs (RTL_FIX). (c) DFT evidence tied 0 matches UD-003 evidence-sized + OI-DFT (EVIDENCE_DEFERRED).",
  "downstream":"normative successor adds M01 lifecycle_strap top port + connection to M04; RTL_FIX for tied match inputs; DFT stays fail-closed.",
  "closure_test":"assert M01 has a lifecycle_strap input driven by a POR-latched source; negative: strap=DEV/LOCKED reaches M04; profile/compat driven by real match signals not constants."},
 {"id":"RTLDEF-M01-011","sev":"P0","cls":"RTL_FIX",
  "authority":"m01_contract (first_fault_aggregator.policy)",
  "rationale":"Contract mandates first-event-wins + clear requires ALL guards (source inactive, context drained, epoch/sequence match, authorized); envelope carries REQID+EVENT_EPOCH source-context. RTL stores only payload and direct-clears on snapshot_request. m05 is read-only consumer; snapshot_request is the COUNTER snapshot, not fault clear.",
  "downstream":"RTL only; no normative change. M01 must latch {winner_leg,member,epoch,payload} + 5-guard clear.",
  "closure_test":"formal: onehot0 ACK; clear blocked unless all 5 guards true; snapshot_request does not clear sticky fault."},
 {"id":"RTLDEF-M02-005","sev":"P1","cls":"REVISE",
  "authority":"m02_contract (epoch_counter) + clock_reset_contract (reset_epoch) — reconcile to detailed MAS",
  "rationale":"CROSS-AUTHORITY CONFLICT (verified). Detailed MAS M02 MAS.md:55/113 = cold-POR-only epoch (RTL matches). Structured m02 JSON + mas.json = 'each domain reset release cycle'. The two architecture authorities disagree; RTL follows the detailed MAS. Reconcile the structured JSON (and the local verify predicate) to cold-POR-only. Not RTL_FIX — RTL already matches the authoritative detailed policy.",
  "downstream":"normative successor: edit m02 module JSON + mas.json epoch wording to cold-POR-only + warm/fault handled by bridge-local generation; align WP-SYS test name (no before==after EPOCH_ADVANCED).",
  "closure_test":"cross-projection: mas.json epoch policy == detailed MAS == RTL == test predicate; warm-reset does not bump system epoch."},
 {"id":"RTLDEF-M03-005","sev":"P1","cls":"REVISE",
  "authority":"m03_contract",
  "rationale":"m03 declares dram_init_req/hipi_retrain_req/gpgpu_scoped_reset_req as protocol 'handshake' but the contract does NOT define the ack counterpart port, the scoped-reset target scope, or completion semantics. Ambiguous/underspecified => REVISE to define req/ack + scope, then RTL follows.",
  "downstream":"normative successor: add *_ack ports + scoped-reset scope enumeration to m03 contract + mas connections.",
  "closure_test":"each sub-request is level-until-accepted with an ack; scoped reset covers the declared scope (M08/GPU as specified)."},
 {"id":"RTLDEF-M03-007","sev":"P0","cls":"RTL_FIX",
  "authority":"clock_reset_contract (release_sequence_detail) + m03_contract (FSM guards)",
  "rationale":"VERIFIED contract spells out HIPI sideband->training->compat->rst_mem_n+DRAM init->rst_gpgpu_n(last, after memory ready); m03 FSM INITIALIZING->OPERATIONAL guard = compat_pass AND dram_init_valid AND gpgpu_wrapper_ready. RTL releases on level ACK only. Contract is right, RTL wrong.",
  "downstream":"RTL only; no normative change. Merge release intent with milestone FSM.",
  "closure_test":"no-force cold boot: rst_gpgpu_n asserted until dram_init_valid && wrapper ready; negative mutation: release before memory ready must FAIL."},
 {"id":"RTLDEF-M03-008","sev":"P1","cls":"RTL_FIX",
  "authority":"m03_contract (FSM RESET->EARLY_MGMT guard)",
  "rationale":"Contract guard = clk_sys qualified AND default-deny active AND lifecycle decoded. RTL uses only clk_qualified[0]. Contract right.",
  "downstream":"RTL only.",
  "closure_test":"illegal/undecoded lifecycle keeps M03 in RESET/safe; leaving RESET requires all three conjuncts."},
 {"id":"RTLDEF-M04-005","sev":"P1","cls":"REVISE",
  "authority":"connection_graph (wp-integration) + m04_contract",
  "rationale":"m04 defines real outputs firewall_aperture_enable[6]/dft_enable/audit_log_*, but connection_graph (68 conns) carries NONE of them to an enforcement point. Connectivity gap (silent) => REVISE to add enforcement connections; manifest_*match tied true is an RTL_FIX tail.",
  "downstream":"normative successor: add M04 firewall/DFT/audit -> enforcement connections in connection_graph + mas.json.",
  "closure_test":"policy-to-consumer matrix: every M04 enforcement output reaches its consumer; LOCKED deny-path negative tests."},
 {"id":"RTLDEF-M04-006","sev":"P1","cls":"RTL_FIX",
  "authority":"m04_contract (reset_state + firewall_default_deny from POR)",
  "rationale":"Contract: lifecycle determined by strap at POR; firewall default-deny always 1 from POR. RTL async-resets lifecycle_r=TEST and samples strap on first clk_sys edge, granting under TEST during the reset window. Contract right.",
  "downstream":"RTL only (plus M01-004 strap source once added).",
  "closure_test":"no debug/JTAG/DFT/aperture grant before lifecycle_valid; reset-window access denied."},
 {"id":"RTLDEF-M05-003","sev":"P1","cls":"INTERPRET",
  "authority":"m05_contract (register_semantics) + address_map_contract (DEFAULT_DENY_HOLE)",
  "rationale":"Contract ALREADY resolves it: reserved BITS = read-as-zero/write-ignore (RAZ/WI); unimplemented OFFSETS = DECERR. RTL returning OKAY+0 for unimplemented offsets is the misread (that part is RTL_FIX); reserved-bit RAZ/WI is contract-correct. Primary = INTERPRET (contract already answers the 'default-deny vs RAZ/WI' question), with an RTL_FIX tail for unmapped-offset DECERR.",
  "downstream":"no normative change; RTL returns DECERR on unmapped offsets, RAZ/WI on reserved bits.",
  "closure_test":"read unmapped offset -> DECERR; read reserved bits in a mapped reg -> 0 + OKAY."},
 {"id":"RTLDEF-M05-004","sev":"P1","cls":"EVIDENCE_DEFERRED",
  "authority":"address_map_contract (authority_split.system_registers_rdl) + m05_contract",
  "rationale":"Contract names the RDL as authority but no RDL source file is present under contracts and no equivalence tooling/evidence exists. Needs the sealed RDL + a machine equivalence check (SystemRDL/regblock vs RTL). External artifact.",
  "downstream":"EVIDENCE: obtain sealed RDL + run field-by-field equivalence; until then M05 CSR capability is evidence-pending.",
  "closure_test":"machine equivalence RDL<->RTL: every field addr/width/access/reset/clear matches."},
 {"id":"RTLDEF-M06-005","sev":"P1","cls":"INTERPRET",
  "authority":"interconnect_contract (control_fabric) + m06_contract",
  "rationale":"Contract: global max 1 accepted op, read/write not concurrent, AW/W half-transaction blocks owner handover; AXI has NO timeout (watchdog cannot produce early B/short R). So 'no timeout/abort' is CONTRACT-MANDATED, not a defect. Global-max-1 already forbids concurrent AW/W. Primary INTERPRET; a minor REVISE note only if an explicit AW/W admission token is desired.",
  "downstream":"no normative change; RTL must honor single-outstanding + quiescent handover (already specified).",
  "closure_test":"AW/W half-transaction blocks owner switch until B; no early/timeout B."},
 {"id":"RTLDEF-M08-002","sev":"P0","cls":"RTL_FIX",
  "authority":"connection_graph (CONN-019) + m03_contract (gate semantics) + m08_contract (missing port)",
  "rationale":"CONN-019 M03.launch_gate->M08.launch_gate exists; m03 obligation = launch gate closed in all states except OPERATIONAL. RTL doesn't gate the doorbell. Primary RTL_FIX; minor REVISE: m08 contract port table omits launch_gate (self-inconsistency: connection exists, port unlisted).",
  "downstream":"RTL_FIX (gate doorbell); normative successor adds launch_gate to m08 declared ports.",
  "closure_test":"doorbell rejected unless OPERATIONAL && epoch stable && not quiescing -> explicit error completion."},
 {"id":"RTLDEF-M08-004","sev":"P0","cls":"RTL_FIX",
  "authority":"m08_contract (source_id_scoreboard outstanding=16 + TL size map)",
  "rationale":"Contract: memory_access outstanding=16 (scoreboard), TL size io_out_a_0_bits_size[6:0] must be honored, m_axi has awlen[8]/awsize[3]/awburst[2]. RTL forces 1-outstanding + LEN=0 + SIZE=128B, ignoring TL size/burst. Contract right.",
  "downstream":"RTL only (or narrow the capability explicitly — but contract says 16 + full size).",
  "closure_test":"16 concurrent source-ids conserved; LEN>0 burst handled; TL size honored end-to-end."},
 {"id":"RTLDEF-M09-004","sev":"P0","cls":"RTL_FIX",
  "authority":"m09_contract + cdc_rdc_matrix/cdc_inventory (CDC-02 drain_semantics)",
  "rationale":"Contract: drain = backpressure until empty (outstanding-based), epoch_drain_count is a WATCHDOG not the criterion; 'no stale data leaks'. RTL uses fixed 32-cycle window as the drain criterion. Contract right.",
  "downstream":"RTL only.",
  "closure_test":"epoch boundary asserts FIFO empty + B/R complete before proceeding; watchdog only bounds the wait."},
 {"id":"RTLDEF-M10-007","sev":"P0","cls":"RTL_FIX",
  "authority":"interconnect_contract (transaction_shape) + address_map_contract (overflow-safe end) + m10_contract",
  "rationale":"Contract boundary_rules = no 4KiB crossing, no aperture crossing, INCR-only, 128B aligned, 65-bit overflow-safe end_excl. RTL checks start addr + SIZE/BURST only. Contract right.",
  "downstream":"RTL only.",
  "closure_test":"per-beat/end-addr legality: 4KiB/aperture/wrap/overflow all -> DECERR in bounded time."},
 {"id":"RTLDEF-M12-001","sev":"P1","cls":"RTL_FIX",
  "authority":"cdc_rdc_matrix (CDC primitive) + m12_contract",
  "rationale":"Contract crossing_primitive = 5x cbb_async_fifo_gray (named CBB), consistent across cdc_inventory CDC-03 + mas.json. RTL uses a private custom async_gray_fifo (second reset/pointer/constraint set). Contract right — use the named CBB. (Related governance gap is CBB-002.)",
  "downstream":"RTL_FIX: replace private FIFO with cbb_async_fifo_gray. Governance tracked in CBB-002.",
  "closure_test":"M12 instantiates cbb_async_fifo_gray; single CDC constraint/formal owner."},
 {"id":"RTLDEF-M12-005","sev":"P0","cls":"RTL_FIX",
  "authority":"m12_contract + cdc_rdc_matrix/cdc_inventory (CDC-03 drain_semantics)",
  "rationale":"Contract: drain-before-reset + backpressure until empty + epoch flush; preserves AW/W association + channel order + epoch. RTL drain doesn't block new ingress and only checks the request FIFO. Primary RTL_FIX; minor REVISE to ENUMERATE the ingress-block scope across AW/W/AR+B/R+downstream (contract implies but doesn't enumerate).",
  "downstream":"RTL_FIX; normative successor may enumerate ingress-block scope in m12/cdc contract.",
  "closure_test":"during drain: new AW/W/AR blocked, all channels + downstream outstanding drained before drain_complete."},
 {"id":"RTLDEF-M14-002","sev":"P0","cls":"RTL_FIX",
  "authority":"interconnect_contract (transaction_shape) + m14_contract (read/write_flow legality)",
  "rationale":"M14 is the S0 slave terminating the interconnect shape law (INCR-only, 128B, 4KiB/aperture/burst-end); read/write_flow step1 = 'legality checked'; error_response = decode/shape -> SLVERR/DECERR. RTL ignores size/burst/cache/prot. Contract right.",
  "downstream":"RTL only (authorized-write DRAM scope).",
  "closure_test":"per-beat addr advance + shape legality; unsupported shape -> SLVERR/DECERR, no early B/short R."},
 {"id":"RTLDEF-M14-009","sev":"P1","cls":"RTL_FIX",
  "authority":"m14_contract (ecc.rmw_policy)",
  "rationale":"Contract: partial write => line-locked RMW (read old data/check, decode, merge, re-encode, commit); ue_on_old_data => write fails no partial commit; RMW is CONTROLLER-owned (M14). RTL pushes masking to M15 + overwrites check. Contract right.",
  "downstream":"RTL only (M14 authorized-write).",
  "closure_test":"partial WSTRB -> RMW with ECC re-encode; UE on old data blocks commit; check bits consistent."},
 {"id":"RTLDEF-M15-001","sev":"P1","cls":"RTL_FIX",
  "authority":"m15_contract (behavioral_model.storage)",
  "rationale":"Contract: sparse ASSOCIATIVE store, no full 1GiB alloc, USER_CAPACITY_BYTES=1GiB, SYS-036=1GiB, 30-bit DPA must map. A fixed 256-line array that truncates/aliases the DPA violates 'sparse associative + 1GiB'. RTL_FIX (unless it is genuinely associative with full-width tags + explicit eviction-error, in which case INTERPRET). Adjudicated RTL_FIX: enforce full-DPA-width tags + eviction/resource error, never depth-as-capacity.",
  "downstream":"RTL only (M15 behavioral model, authorized-write).",
  "closure_test":"arbitrary 30-bit DPA read/write maps or returns explicit resource error; no silent aliasing/truncation."},
 {"id":"RTLDEF-M15-004","sev":"P1","cls":"RTL_FIX",
  "authority":"m15_contract (state_machine)",
  "rationale":"Contract state_machine has QUIESCED with READY->QUIESCED (all drained, refresh maintained) + QUIESCED->READY (resume command). RTL has no transition into QUIESCED + unconditional next-cycle return. Contract right.",
  "downstream":"RTL only.",
  "closure_test":"reachability: QUIESCED entered on request, held until resume, refresh maintained throughout."},
 {"id":"RTLDEF-M15-009","sev":"P1","cls":"RTL_FIX",
  "authority":"m15_contract (state_machine — adjudicate WITH M15-004)",
  "rationale":"Same QUIESCED lifecycle area as M15-004; contract READY->QUIESCED='refresh maintained' covers refresh-during-quiesce. No distinct contract fact. RTL_FIX, closed together with M15-004.",
  "downstream":"RTL only; single fix closes both.",
  "closure_test":"refresh continues during QUIESCED; resume handshake defined; hold/reachability property."},
 {"id":"RTLDEF-M17-005","sev":"P1","cls":"RTL_FIX",
  "authority":"m17_contract (occ_interface + scan_architecture.clock_rules)",
  "rationale":"Contract: occ_capture_pulse[4] = per-domain at-speed pulse, one per 500MHz root; each root has INDEPENDENT OCC; at-speed uses the qualified functional source not scan_clk. RTL sources one clk_sys pulse for all four. Contract right. (Note: full OCC insertion timing is post-insertion EVIDENCE, but the per-domain structure is contract-mandated => RTL_FIX for the structure.)",
  "downstream":"RTL for the 4-independent-OCC structure; quantitative at-speed timing remains post-insertion evidence.",
  "closure_test":"four per-domain OCC capture pulses sourced from their own roots; no single-clk_sys fan-out."},
 {"id":"RTLDEF-CBB-002","sev":"P1","cls":"REVISE",
  "authority":"cdc_rdc_matrix (CDC primitive fact) + module_tree + authority_registry (NO current CBB-library owner — the gap)",
  "rationale":"CDC primitives are consistently NAMED, but module_tree is a flat 18-module list with NO CBB-library node and authority_registry has NO CBB/compile-order/constraint/waiver/formal-ownership authority_key. The per-instance use of the named primitive is contract-consistent; the UNIFICATION GOVERNANCE is missing from the architecture. CBB stays READ-ONLY for implementation (instantiate-only) but the governance gap requires architecture adjudication => REVISE (add CBB-library authority). Does not authorize editing CBB RTL.",
  "downstream":"normative successor: add CBB-library node to module_tree + a CBB-catalog authority_registry entry (compile-order + shared constraint/waiver + formal owner). Implementation stays instantiate-only.",
  "closure_test":"authority_registry has a cbb_library entry; module_tree has the CBB node; every crossing references the catalog primitive + shared constraint set; no private FIFO/mailbox (closes M12-001 governance)."},
]

# per-class routing string
ROUTE = {"INTERPRET":"no-normative-change; RTL follows existing contract (or RTL_FIX tail)",
         "REVISE":"normative architecture successor required (changes MAS/contract bytes)",
         "RTL_FIX":"no-normative-change; contract correct, RTL repair in a future RTL round",
         "EVIDENCE_DEFERRED":"fail-closed; needs external artifact/tool/PHY evidence"}
for f in F:
    f["route"] = ROUTE[f["cls"]]

# ── normative M01 port + connection map (verified) ──
M01_PORTS = [
 {"name":"clk_sys","dir":"in","width":1,"domain":"clk_sys","reset":None,"protocol":"clock","disposition":"connected","authority":"m01_contract","test":"clock present/qualified"},
 {"name":"clk_gpgpu","dir":"in","width":1,"domain":"clk_gpgpu","reset":None,"protocol":"clock","disposition":"connected","authority":"m01_contract","test":"clock present"},
 {"name":"clk_mem","dir":"in","width":1,"domain":"clk_mem","reset":None,"protocol":"clock","disposition":"connected","authority":"m01_contract","test":"clock present"},
 {"name":"clk_hipi","dir":"in","width":1,"domain":"clk_hipi","reset":None,"protocol":"clock","disposition":"connected","authority":"m01_contract","test":"clock present"},
 {"name":"ref_clk","dir":"in","width":1,"domain":"ref_clk","reset":None,"protocol":"clock","disposition":"connected","authority":"m01_contract","test":"must-run ref heartbeat (M02-002)"},
 {"name":"por_n","dir":"in","width":1,"domain":"async","reset":"self","protocol":"reset","disposition":"connected","authority":"m01_contract","test":"async assert / sync deassert per domain"},
 {"name":"io_host_req_bits","dir":"in","width":352,"domain":"clk_sys","reset":"rst_sys_n","protocol":"axi4-lite/host-envelope(19 fields)","disposition":"REVISE: currently NO consumer (RTLDEF-M01-002); envelope must be frozen or interface removed","authority":"m01_contract + interconnect_contract(host envelope)","test":"host request decoded to a transaction with valid/tag/completion"},
 {"name":"io_host_rsp","dir":"out","width":34,"domain":"clk_sys","reset":"rst_sys_n","protocol":"axi4-lite(32 data+2 resp)","disposition":"REVISE: currently latches last read only; needs valid/tag/completion","authority":"m01_contract","test":"one request -> one tagged response"},
 {"name":"hipi_tx_data","dir":"out","width":768,"domain":"clk_hipi","reset":"rst_hipi_n","protocol":"hipi-paif","disposition":"blocked (M11 partial fail-closed)","authority":"m11_contract","test":"fail-closed until PHY evidence"},
 {"name":"hipi_rx_data","dir":"in","width":768,"domain":"clk_hipi","reset":"rst_hipi_n","protocol":"hipi-paif","disposition":"blocked (M11 partial fail-closed)","authority":"m11_contract","test":"fail-closed until PHY evidence"},
 {"name":"tck","dir":"in","width":1,"domain":"tck","reset":None,"protocol":"jtag","disposition":"connected","authority":"m16_contract","test":"IEEE1149.1 (evidence-pending BSDL)"},
 {"name":"tms","dir":"in","width":1,"domain":"tck","reset":None,"protocol":"jtag","disposition":"connected","authority":"m16_contract","test":"TAP FSM"},
 {"name":"tdi","dir":"in","width":1,"domain":"tck","reset":None,"protocol":"jtag","disposition":"connected","authority":"m16_contract","test":"scan-in"},
 {"name":"tdo","dir":"out","width":1,"domain":"tck","reset":None,"protocol":"jtag","disposition":"connected","authority":"m16_contract","test":"scan-out"},
 {"name":"tdo_oe","dir":"out","width":1,"domain":"tck","reset":None,"protocol":"jtag","disposition":"connected","authority":"m16_contract","test":"output-enable"},
 {"name":"irq","dir":"out","width":1,"domain":"clk_sys","reset":"rst_sys_n","protocol":"level-irq","disposition":"connected (CONN-068 from M05.irq_pending)","authority":"m05_contract","test":"irq asserts on real CSR/RAS event"},
]
# missing-but-required top ports surfaced by adjudication (REVISE)
M01_REQUIRED_ADDITIONS = [
 {"name":"lifecycle_strap","dir":"in","width":2,"domain":"async/AON","reset":"por_n","protocol":"POR-latched strap","disposition":"REVISE: NOT in the 16-port contract; required by M04 (RTLDEF-M01-004); add top pin + POR-latched source","authority":"m04_contract","test":"strap sampled at POR; DEV/LOCKED/TEST reach M04; default-deny before valid"},
]
# M01-touching connections (verified from connection_graph.json)
M01_CONN = [
 {"id":"CONN-022","src":"M03.first_fault_evt_payload_o","dst":"M01.ff_leg0","proto":"first-fault","width":168,"crossing":"none(clk_sys)","cdc":None},
 {"id":"CONN-023","src":"M04.first_fault_evt_payload_o","dst":"M01.ff_leg0","proto":"first-fault","width":168,"crossing":"none(clk_sys)","cdc":None},
 {"id":"CONN-024","src":"M05.first_fault_evt_payload_o","dst":"M01.ff_leg1","proto":"first-fault","width":168,"crossing":"none(clk_sys)","cdc":None},
 {"id":"CONN-025","src":"M06.first_fault_evt_payload_o","dst":"M01.ff_leg1","proto":"first-fault","width":168,"crossing":"none(clk_sys)","cdc":None},
 {"id":"CONN-026","src":"M07.first_fault_evt_payload_o","dst":"M01.ff_leg1","proto":"first-fault","width":168,"crossing":"none(clk_sys)","cdc":None},
 {"id":"CONN-027","src":"M08.first_fault_evt_payload_o","dst":"M01.ff_leg2","proto":"first-fault","width":168,"crossing":"CDC-07 clk_gpgpu->clk_sys","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-028","src":"M10.first_fault_evt_payload_o","dst":"M01.ff_leg3","proto":"first-fault","width":168,"crossing":"CDC-08 clk_mem->clk_sys","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-029","src":"M14.first_fault_evt_payload_o","dst":"M01.ff_leg3","proto":"first-fault","width":168,"crossing":"CDC-08 clk_mem->clk_sys","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-030","src":"M11.first_fault_evt_payload_o","dst":"M01.ff_leg4","proto":"first-fault","width":168,"crossing":"CDC-09 clk_hipi->clk_sys","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-031","src":"M13.first_fault_evt_payload_o","dst":"M01.ff_leg5","proto":"first-fault","width":168,"crossing":"CDC-09 clk_hipi->clk_sys(dedicated)","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-032","src":"M09.first_fault_evt_payload_o","dst":"M01.ff_leg6","proto":"first-fault","width":168,"crossing":"CDC-08 clk_mem->clk_sys","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-033","src":"M12.first_fault_evt_payload_o","dst":"M01.ff_leg6","proto":"first-fault","width":168,"crossing":"CDC-08 clk_mem->clk_sys","cdc":"cbb_req_ack_sync"},
 {"id":"CONN-048","src":"M02.rst_sys_n","dst":"M01.rst_sys_n","proto":"reset","width":1,"crossing":"none","cdc":None},
 {"id":"CONN-058","src":"M17.scan_enable","dst":"M01.scan_enable","proto":"dft","width":1,"crossing":"none","cdc":None},
 {"id":"CONN-068","src":"M05.irq_pending","dst":"M01.irq","proto":"level-irq","width":1,"crossing":"none(clk_sys)","cdc":None},
]

# ── semantic resolutions (Phase-1 step 5) ──
SEMANTIC = {
 "boot_milestones":"POR -> M02 qualify clk_sys -> M02 self-release rst_sys_n -> M03 level-ACK -> HIPI sideband+training -> software compat -> rst_mem_n + DRAM init (dram_init_valid) -> wrapper initialized-ready -> rst_gpgpu_n LAST. Truthful milestone with partial M11 = PARTIAL_READY (SIDEBAND_ALIVE) NOT OPERATIONAL. Authority: clock_reset_contract.release_sequence_detail + m03 FSM.",
 "epoch_semantics":"COLD-POR-ONLY system epoch (detailed MAS M02 MAS.md:55/113 authoritative): current_epoch increments only on cold POR-aligned reset-domain init, wraps only on cold POR, held-level valid. Warm/fault per-domain reset does NOT bump the system epoch; stale-completion detection uses per-domain reset_epoch tags + bridge-local drain. REVISE the structured JSON to match (RTLDEF-M02-005). M02 is the single system-epoch owner broadcasting to 14 consumers.",
 "host_request_response_envelope":"io_host_req_bits[351:0] = 19 packed host_req fields (AXI4-Lite ingress via HIPI M11->M13->M06->M07); io_host_rsp[33:0] = 32 data + 2 resp. REVISE: freeze the transaction envelope (valid/tag/completion) OR remove the pseudo-interface — currently unconsumed (RTLDEF-M01-002). Authority: m01_contract + interconnect_contract.",
 "supported_axi_tl_shapes":"AXI4/AXI4-Lite: INCR only (no WRAP), 128B aligned (AxADDR[6:0]==0), no 4KiB/aperture crossing, 65-bit overflow-safe end. TL: honor io_out_a_0_bits_size[6:0]; M08 scoreboard 16 outstanding. Authority: interconnect_contract.transaction_shape + m08 scoreboard.",
 "unsupported_request_termination":"Unsupported/unmapped/illegal-shape requests must be ACCEPTED in bounded time and terminated with DECERR/SLVERR (no infinite backpressure, no early B/short R). Authority: address_map_contract(DEFAULT_DENY_HOLE) + interconnect_contract.error_response.",
 "lifecycle_default_deny":"Firewall default-deny = 1 from POR (m04). lifecycle strap POR-latched; before lifecycle_valid ALL of {jtag_bus_grant, sysdbg_access_grant, dft_enable, firewall_aperture} = 0. LOCKED aperture/debug not bypassable. Authority: m04_contract.",
 "hipi_dram_dft_capability_boundaries":"HIPI M11 = truthful digital PARTIAL profile, fail-closed (PAIF/CRC/ARQ blocked pending PHY evidence). DRAM M15 = behavioral sparse-associative model (not real array/PHY). DFT M16/M17/M18 = evidence-sized widths, sentinel=0, post-insertion evidence-pending; per-domain OCC structure IS contract-mandated (M17-005 RTL_FIX). None may be 'completed' with guessed params. Authority: m11/m15/m16/m17/m18 contracts + UD-003/OI-* blockers.",
}

# merge into the JSON
d = json.load(open(OUT))
d["findings"] = F
d["normative_m01_port_map"] = {
    "source":"architecture/contracts/modules/mgmt/m01_gpgpu_chiplet_top.json (16 ports, VERIFIED) + connection_graph.json (M01-touching subset)",
    "canonical_ports_16": M01_PORTS,
    "required_additions_REVISE": M01_REQUIRED_ADDITIONS,
    "m01_touching_connections": M01_CONN,
    "first_fault_fanin":"14 producers over 7 legs (leg0/1 same-domain clk_sys; legs 2-6 via CDC-07/08/09 cbb_req_ack_sync). Matches m01 first_fault_aggregator + mas.json first_fault_network (168-bit envelope).",
}
d["semantic_resolutions"] = SEMANTIC
d.pop("findings", None) or None
d["findings"] = F
with open(OUT,"w") as fh:
    json.dump(d, fh, indent=2, ensure_ascii=False)
sha=hashlib.sha256(open(OUT,'rb').read()).hexdigest()
# tallies
from collections import Counter
c=Counter(f["cls"] for f in F)
print("adjudication written:",OUT)
print("classes:",dict(c),"total:",len(F))
print("M01 ports:",len(M01_PORTS),"+ required additions:",len(M01_REQUIRED_ADDITIONS),"; M01 connections:",len(M01_CONN))
print("phase1_adjudication.json sha256:",sha)
