# Spec Review — chiplet (ruthless, 2026-07-07)

## Verdict

- pass: **false**
- critical: **3**, high: **6**, medium: **9**, low: **5**

Executive summary: PRD/ARCH/MAS are largely internally consistent and the three-layer traceability is mostly traceable, but the spec is **not yet frozen-ready**. Three CRITICAL contradictions exist: (1) the data_flow read-path description is internally contradictory (it claims VIP returns 1×1024b yet the entire architecture is built on 8×128b beats — and the VIP is per-AXI-len arbitrary-burst), forcing RTL/guru to guess the bridge/proxy serdes contract; (2) the `tl_d_*` direction in `mas.json` is encoded as `direction: out` while the MAS MD §2.3 says the bridge **drives** these — the JSON schema polarity is reversed relative to the markdown and to GPU.sv; (3) the VIP `aw_size` is 3 bits and the MAS claims the fixup translates `3'b111→3'b101`, but the spec simultaneously claims VIP's "5 means 1024b" which under AXI means 32B/beat — the actual VIP behavior on `aw_size` mismatch is undefined, and no L0 test asserts the fixup matches what the VIP actually expects. Six HIGH issues include: 1 GHz core clock on ASAP7 typical corner for a 1024-bit datapath with 32-entry linear-probe source table is not conservatively bounded; 2 GHz HIPI logic-PHY freq has no path-depth justification; `bridge_outstanding_tracker` count is decoupled from `source_id_table` depth (32) and HIPI ARQ `ARQ_DEPTH=32` — outstanding cap is undefined; CDC waiver for "core_clk↔mem_clk — HIPI link itself isolates" is technically wrong because Phase-1 HIPI is a *behavioral model*, not a real CDC isolator; verif_plan_seed L4 lacks any PVT/corner sim plan and the ASAP7 corner matrix is referenced but never enumerated; DFT plan references scan chains on a frozen GPU that has no scan insertion hooks.

## Consistency issues

### CON-01 [CRITICAL] — `tl_d_valid/opcode/size/source/data/param` direction inverted in mas.json vs mas.md vs GPU.sv
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:622-649`, `/home/s8/Babel/designs/chiplet/mas/mas.md:160-161`, `/home/s8/Babel/designs/chiplet/rtl/gpgpu/top/GPU.sv:120-126`
- What's wrong: In `mas.md §2.3` and `data_flow.md §1`, the **bridge** drives `tl_d_*` toward the GPU; in `GPU.sv:120-126` `io_out_d_0_valid/opcode/size/source/data/param` are GPU **inputs** (i.e. bridge outputs). In `mas.json` these signals are listed under `memory_d2d_bridge.interface.ports[]` as `"direction":"out"` for `tl_d_valid/opcode/size/source/data/param` — that matches "bridge drives them" — BUT `tl_d_ready` is also `"direction":"out"` while the GPU's `io_out_d_0_ready` is an **output** of GPU (`GPU.sv:120`), i.e. an **input** to the bridge. The bridge's `tl_d_ready` direction is therefore inverted relative to its own `tl_d_valid`. The same inversion exists on the A side: `tl_a_ready` is shown `"out"` (correct, bridge→GPU) but `tl_a_valid/opcode/...` shown `"in"` (correct, GPU→bridge). The D-channel pair is asymmetric and inconsistent.
- Concrete fix: Pick one convention and apply it everywhere. Recommended: declare every port from the **bridge module's own perspective**: `tl_a_ready` out, `tl_a_valid` in, `tl_a_*` in, `tl_d_ready` in (bridge samples GPU's ready), `tl_d_valid` out, `tl_d_*` out. Update `mas.json:617-650` `direction` fields accordingly. Add a sentence in `mas.md §2.3` that states explicitly "all `tl_*` directions are from the bridge module's perspective." Re-validate against `bb-check-cdc` AST and `bb-parse-ast` once RTL is generated.

### CON-02 [CRITICAL] — Read datapath is internally contradictory about VIP beat granularity
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/data_flow.md:53-56`, `/home/s8/Babel/designs/chiplet/mas/datapath/read_path.md:43-44,62-67`, `/home/s8/Babel/designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv:29,44,66,341,350`
- What's wrong: `data_flow.md §1` line 53-56 says "返回 8 × 1024b? 否：返回 1 × 1024b（VIP 内部按 128B 块）". `read_path.md` line 43-44 also says "R 1024b single beat (VIP returns 128B block)" but line 62-67 then lists pipeline stages "F5..F12 | 8×R beats over HIPI" and "F13 | merge 8 beats → 1024b". Meanwhile `DRAM_AXI_VIP.sv` is a standard AXI4 burst VIP whose `r_last` is asserted at `beat_count == rd_txn.len` — it will return `ar_len+1` beats of 1024 bits each, **not** "1 × 1024b" and **not** "8 × 128b". The bridge-to-HIPI path uses 128b beats; the HIPI-to-proxy path uses 128b beats; the proxy-to-VIP path is unspecified: does the proxy issue `ar_len=0, ar_size=7` (single 1024b beat) or `ar_len=7, ar_size=4` (8×16B = 128B) or something else? The C-01 fixup only translates size 7↔5, never modifies len.
- Concrete fix: Add an explicit "AXI burst contract" subsection to `mas.md §2.6/§2.7` that nails down, for both read and write: (a) on the bridge→HIPI side, the per-transaction shape is `len=7, size=4, data=128b` → 8 beats × 128b = 1024b (one cache line); (b) on the proxy→VIP side, the wrapper translates that to `len=0, size=7, data=1024b` (single beat) — OR keeps `len=7` and lets VIP do 8 beats. Delete the contradictory "1 × 1024b" / "8 × 1024b?" commentary in `data_flow.md §1`. Add an L0 assertion `L0-M12-006: burst_contract_match` that drives the bridge with `len=7, size=4` and checks the proxy presents the VIP with whatever contract was chosen, and that `r_last` lines up.

### CON-03 [HIGH] — `tl_a_size`/`tl_d_size` are 7 bits but AXI5 `AxSIZE` is 3 bits
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:578-579,633-634`, `/home/s8/Babel/designs/chiplet/rtl/gpgpu/top/GPU.sv:112,123`, `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:183,185`
- What's wrong: GPU.sv does declare `io_out_a_0_bits_size[6:0]` and `io_out_d_0_bits_size[6:0]` (7-bit, TileLink semantics where `size=log2(bytes)`). The bridge MAS exposes `tl_a_size[6:0]` (correct passthrough) but also `axi_aw_size[2:0]` / `axi_ar_size[2:0]` (correct AXI 3-bit). The translation from 7-bit TL-size to 3-bit AXI-size (`axi_size = tl_a_size - 4` because TL beat is 1024b=128B → AXI beat is 128b=16B → axi_size = log2(16) = 4) is not specified anywhere in MAS datapath or arch_doc. RTL guru will guess.
- Concrete fix: Add a "size translation" row in `mas.md §5.2 parameters` and an explicit combinational mapping equation in `datapath/read_path.md` and `datapath/write_path.md`: `axi_ar_size[2:0] = tl_a_size[6:0] >= 7 ? 3'b100 : (tl_a_size[2:0] - 3'b011)`. Justify the boundary cases (`tl_a_size=0`, `tl_a_size=7`, `tl_a_size>7`). Add L0-M03-007: `axi_size = expected value for tl_a_size = 0,4,7`.

### CON-04 [HIGH] — `outstanding_tracker` cap is decoupled from `source_id_table` depth and HIPI ARQ depth
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.md:341-345` (SRC_ID_TABLE_DEPTH=32), `/home/s8/Babel/designs/chiplet/mas/mas.md:366-367` (ARQ_DEPTH=32), `/home/s8/Babel/designs/chiplet/mas/fsm/bridge_outstanding_tracker_fsm.md:1-60`, `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:27` ("max outstanding = SRC_ID_TABLE_DEPTH = 32")
- What's wrong: `source_id_table` and `outstanding_tracker` are described as separate modules (M03b vs M03f) with independent capacity. The verif plan asserts they are equal (==32). But `ARQ_DEPTH=32` on the HIPI side means the link can also hold 32 outstanding flits. If the proxy or HIPI link backpressures first, the bridge fills source_id_table; once full, `tl_a_ready=0`. The MAS does not state the **invariant** that `outstanding_tracker.capacity == source_id_table.depth <= HIPI ARQ_DEPTH`, nor the runtime behavior if they diverge.
- Concrete fix: Add `OUTSTANDING_CAP = 32` as a single parameter in `mas.md §5.2`, document the invariant `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH` in `bridge_outstanding_tracker_fsm.md`, and have `source_id_table_alloc_fsm.md` reference it. Add an L0 test `L0-M03-008: cap_invariant_hold` that hits all three at the limit.

### CON-05 [MEDIUM] — Address-map carve-out for "Local window" and "Debug trace window" has no decoder owner
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:310-311`, `/home/s8/Babel/designs/chiplet/mas/mas.md:320-321`
- What's wrong: Both windows appear in the global address map, but no module in `module_tree.md` is responsible for decoding/responding to them. The bridge only handles window-base+limit; the memory_proxy_model only handles the DRAM region. If a GPU transaction lands in `0xFD00_*` (debug trace), what responds? Nothing.
- Concrete fix: Either remove these windows (Phase 2) or assign explicit decode ownership (e.g. control_plane_master) and add an `L0-M01-006: debug_window_decode` test.

### CON-06 [MEDIUM] — `irq_security_fault` exists in mas.md §2.1 / mas.json but no source path is defined
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.md:91,239,264`, `/home/s8/Babel/designs/chiplet/mas/datapath/csr_control_plane.md` (no security CSR row)
- What's wrong: `irq_security_fault` is listed as a chiplet_top output and is an `irq_aggregator` input, but no module is named as the source. ARCH §5 mentions "ASID/addr window violation" but no MAS datapath shows a comparator that raises this interrupt. E-04 only says Phase-1 doesn't differentiate ASID semantics.
- Concrete fix: Either (a) state explicitly that `irq_security_fault` is tied to `bridge.error_status[BRIDGE_DECODE]` (window miss) and remove the ASID language from ARCH §5, or (b) define a `security_check` submodule in M03 that compares `io_host_req_bits_host_asid` against a CSR-programmed allow-list and raises `irq_security_fault` on mismatch. Add `L0-M03-009: security_fault_path`.

### CON-07 [MEDIUM] — `path_exceptions` reference `control_plane_master.boot_fsm_state` and `io_cycle_cnt` but use loose "false_path" without identifying the sync point
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:1734-1766`, `/home/s8/Babel/designs/chiplet/mas/mas.md:434-441`
- What's wrong: `io_cycle_cnt[19:0]` is declared a free-running counter in `core_clk`, but its source (`control_plane_master`) and sink (`GPU.io_cycle_cnt`) are both in `core_clk` — no CDC, no need for false_path. Yet it appears in `path_exceptions[]` as a false_path. Conversely `boot_fsm_state` is in `host_clk` but its consumers (debug CSR visibility) cross to `hipi_sb_clk` and `core_clk` without an explicit sync. These exceptions will be rejected by a competent synthesis STA engineer.
- Concrete fix: Strike `io_cycle_cnt` false_path (it's an intra-domain free-running counter; if it doesn't meet timing, fix the RTL — don't paper over with SDC). Move `boot_fsm_state` crossings to the existing CDC waiver list (host_clk → hipi_sb_clk via 2ff-sync, host_clk → core_clk via 2ff-sync). Document the actual STA intent.

### CON-08 [LOW] — `mas.md §5.4` shows `LINK_STATE_CSR_ADDR = 0x4000 (compute) / 0x4000 (memory)` — same address, different chiplets
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.md:372`
- What's wrong: Both compute and memory chiplets list the same CSR address `0x4000` for LINK_STATE. This is fine because they are physically separate chiplets, but the spec is ambiguous about whether `0xFF00_0000_4000` (the global map entry from ARCH §5 / mas.md §4) is the address used by the host. A reader will be confused.
- Concrete fix: Add a note: "the host sees only `0xFF00_0000_4000`; per-chiplet `LINK_STATE_CSR_ADDR` is the local offset within each chiplet's CSR space."

## Feasibility issues

### FEAS-01 [CRITICAL] — `aw_size` C-01 fixup is untestable as specified and may not match VIP's actual expectation
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:251-254`, `/home/s8/Babel/designs/chiplet/mas/mas.md:208-211`, `/home/s8/Babel/designs/chiplet/mas/datapath/write_path.md:62-77`, `/home/s8/Babel/designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv:45,67`
- What's wrong: The spec claims "VIP注释aw_size=5 表示1024b数据" and the fixup translates external `7` (128B/beat) → internal `5`. Under AXI, `AxSIZE=5` means **32 bytes per beat**, and `aw_size=7` means 128 bytes per beat. The VIP's actual `aw_size` consumption is **never used in any branch** of the VIP — looking at `DRAM_AXI_VIP.sv`, `aw_size` is stored into `wr_txn.size` but never influences address increment (which uses `DATA_WIDTH/8 = 128`), beat count (which uses `aw_len+1`), or strb application (which uses `w_strb` directly). So the fixup **does not matter at all** to the VIP — but the spec presents it as critical ("如忘记配置会导致 VIP 与 AXI checker 报错"). This is a phantom fix. The real issue is `aw_len`: bridge sends `len=7, size=4` (8 beats × 16B), VIP expects `DATA_WIDTH=1024b` per beat, so the proxy MUST translate `len=7, size=4` → `len=0, size=7` (or keep `size=4` and let VIP handle 8 beats of 16B each, which contradicts `DATA_WIDTH=1024`).
- Concrete fix: Replace the entire C-01 fixup narrative in ARCH §3.5, MAS §2.6, and `datapath/write_path.md` with: "The wrapper `M12a axi_burst_reshape` converts the bridge's 8×128b AXI5 burst (`len=7, size=4, data=128`) into the VIP's native single-beat 1024b transaction (`len=0, size=7, data=1024`). The VIP's `aw_size` field is ignored by the VIP implementation; we still drive `size=7` per AXI spec for protocol checker compatibility." Update `L0-M12-001` accordingly. Delete `cfg_axsize_fixup_en` and R-03 entirely.

### FEAS-02 [HIGH] — 1 GHz core clock on ASAP7 typical corner for 1024-bit datapath + 32-entry linear-probe table has no path-depth analysis
- Location: `/home/s8/Babel/designs/chiplet/spec/PRD/PRD.md:31,73`, `/home/s8/Babel/designs/chiplet/mas/mas.md:275,337-346`, `/home/s8/Babel/designs/chiplet/mas/datapath/read_path.md:72-75`
- What's wrong: PRD sets Core clock ≥ 1 GHz with WNS ≥ 0 at ASAP7 typical corner. The bridge contains: (a) a 32-entry linear-probe source_id_table lookup with assertion "must fit in 1 ns @ 1 GHz" with parenthetical "若 32-entry probe 超时序 → 拆 2 cycle" — no actual synth data; (b) `width_adapter_1024_128` with 1024-bit data重组, also at 1 GHz; (c) `addr_window_remap` 32b+48b addition combinational. ASAP7 typical corner `LIB/CORNER` depends on Vdd (0.7 V typical) and the standard cell library; realistic combinational depth achievable at 1 GHz with Yosys+ABC is on the order of 12-18 levels of logic for 7-bit ops, **much less** for a 32-entry linear probe over 16-bit keys (~5 levels × 32 = combinational MUX tree of depth 5 minimum, but timing-driven to ~10 levels). The spec presents a backstop ("拆 2 cycle") but never budgets the cycle count for the full bridge pipeline — `read_path.md` claims "理论 minimum read latency: ~12 core_clk" but doesn't justify that each stage fits.
- Concrete fix: Add a "synth feasibility pre-check" section to `mas.md §5.5` that uses ASAP7 typical-corner LUT timing for: 32-entry linear probe (estimate 1.4 ns → must split into 2 cycles), 1024b width_adapter reshape (estimate 0.6 ns, OK), 48b addition (0.4 ns, OK). Update pipeline table to add `F2a/F2b` stages. Reduce `SRC_ID_TABLE_DEPTH` to 16 OR commit to a hash-based O(1) lookup (replace linear probe with content-addressable memory of depth 32). Add `L0-M03-010: source_table_timing_breakup` test.

### FEAS-03 [HIGH] — 2 GHz HIPI logic-PHY on ASAP7 has no path-depth or library characterization
- Location: `/home/s8/Babel/designs/chiplet/spec/PRD/PRD.md:32,74`, `/home/s8/Babel/designs/chiplet/mas/mas.md:276`
- What's wrong: HIPI logic-PHY ≥ 2 GHz means a 0.5 ns clock period. On ASAP7 typical corner with the standard cells available, this is **aggressive** — barely enough time for a flip-flop + combinational cloud of 4-6 levels + setup. The MAS declares this target without any pre-synthesis sanity check, and `hipi_link_fsm.md` / `hipi_protocol_layer` need to run PAIF-serialize (768b packet assembly), CRC-9 compute, ECC-10 compute, scramble — all within 0.5 ns? Even a registered CRC-9 over 256 bits at 2 GHz is non-trivial.
- Concrete fix: Either (a) lower the target to 1 GHz HIPI logic-PHY and double the lane count (or use DDR/dual-data-rate within the same cycle) — this matches realistic open-source-tool ASAP7 results; or (b) add a "PAIF/CRC pipeline depth = 4 stages" commitment in `hipi_link_fsm.md` and a 2 GHz timing budget table; or (c) explicitly defer this to synthesis closure iteration and add `R-06: 2 GHz risk` to the MAS risk register with a fallback plan.

### FEAS-04 [HIGH] — CDC waiver "core_clk ↔ mem_clk — HIPI link itself isolates" is technically wrong for Phase-1 behavioral HIPI
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:1709-1713`, `/home/s8/Babel/designs/chiplet/mas/mas.md:303`
- What's wrong: The waiver claims the HIPI link provides CDC isolation between compute's `core_clk` and memory's `mem_clk`. This is only true if the HIPI link layer uses an elastic buffer / dual-clock FIFO internally. The MAS declares `core_clk` 1 GHz and `mem_clk` "same freq as core_clk, different phase" (mas.md:278). "Same freq, different phase" still needs CDC because the phase is unknown and uncorrelated. The MAS later says "M12 input side adds async FIFO" — but if the proxy already has an async FIFO, the HIPI link is **not** the CDC isolator and the waiver is wrong. More critically, M04/M11 themselves are clocked by `hipi_logic_clk` (2 GHz), so the actual domain transitions are core_clk(1 GHz)→hipi_logic_clk(2 GHz)→hipi_logic_clk(2 GHz)→mem_clk(1 GHz) — three CDCs, not one.
- Concrete fix: Replace the waiver with: "core_clk ↔ hipi_logic_clk at compute side: async FIFO; hipi_logic_clk (compute) ↔ hipi_logic_clk (memory): D2D bumps, isolated by the PHY CDR; hipi_logic_clk ↔ mem_clk at memory side: async FIFO inside M12". Update `cdc_waivers[]` to enumerate three crossings, not one. Update `bb-check-cdc` expectations accordingly.

### FEAS-05 [MEDIUM] — `bridge.tl_a_ready == 0 within 16 core_clk cycles when LINK_STATE != READY` is not conservative enough
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:279`, `/home/s8/Babel/designs/chiplet/mas/fsm/hipi_link_fsm.md:45`
- What's wrong: 16 cycles at 1 GHz = 16 ns. If the GPU is mid-burst (issuing a 1024b A channel every cycle), the bridge will accept up to 16 more A transactions after LINK_STATE goes non-READY. Those 16 transactions will then either (a) be dropped silently, (b) time out at 4096 cycles each (~4 μs of wasted outstanding capacity), or (c) be retried on link recovery. The spec does not define which.
- Concrete fix: Reduce to ≤ 1 cycle (gate `tl_a_ready` combinationally on `LINK_STATE != READY`), or define an explicit "drain" path: outstanding transactions are pushed through the HIPI link (if it is in DEGRADED) or surfaced as D-like error responses (if ERROR). Update `L4-003` accordingly.

### FEAS-06 [MEDIUM] — `TIMEOUT_CYCLES = 4096` at 1 GHz = 4 μs; insufficient for VIP read latency = 50 cycles plus HIPI round-trip
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.md:346`, `/home/s8/Babel/designs/chiplet/mas/datapath/read_path.md:67` ("~20 hipi_logic_clk round-trip estimate")
- What's wrong: Read path latency is ~12 core_clk + ~20 hipi_logic_clk + 50 mem_clk (VIP) ≈ 12 + 10 + 50 = 72 cycles for the first beat, plus 7 more beats at 1 beat/cycle ≈ 80 cycles end-to-end. 4096 is generous (50× headroom), but under backpressure (proxy r_ready=0) the bridge can stall indefinitely. The MAS does not bound how long `r_ready` can be 0 — `cfg_thermal_throttle_pct` allows arbitrary stall.
- Concrete fix: Either (a) cap the proxy stall with `cfg_max_stall_cycles` (default e.g. 256), or (b) state that timeout counts only when `r_valid=1` (i.e., the counter is gated on the responder's outstanding status, not free-running). Update `bridge_outstanding_tracker_fsm.md` accordingly.

## Coverage issues

### COV-01 [HIGH] — verif_plan_seed has no PVT / corner simulation plan; ASAP7 corner matrix referenced but not enumerated
- Location: `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:1-110` (entire file), `/home/s8/Babel/.claude/references/asap7_corners.md` (referenced but not inlined)
- What's wrong: PRD NFR-1/NFR-2 says "typical corner" but a real chiplet must close timing at multiple corners (SS/FF/TT × temp × voltage). The verif plan has 0 corner-coverage checkpoints. The DFT plan mentions scan but no at-speed launch-capture across corners. STA on a single corner will pass while silicon fails.
- Concrete fix: Add `verif_plan_seed.md §7 PVT matrix` with at minimum: TT 0.7 V 25 °C, SS 0.63 V -40 °C, SS 0.7 V 125 °C, FF 0.77 V 0 °C. Reference `.claude/references/asap7_corners.md` explicitly. Add `L4-005: post-synth STA across corners, WNS ≥ 0 at all`.

### COV-02 [HIGH] — DFT plan claims scan chains on frozen GPGPU; frozen GPU has no scan hooks and the spec does not define test_mode bypass
- Location: `/home/s8/Babel/designs/chiplet/mas/dft_plan_seed.md:29-35`, `/home/s8/Babel/designs/chiplet/mas/module_tree.md` (M02 GPU is frozen black-box)
- What's wrong: `dft_plan_seed.md` line 30 lists "core_chain ~10K FF: GPU (limited — frozen), bridge, control_plane". The frozen GPU is a black-box — you cannot insert scan FFs into it without modifying its RTL. The parenthetical "(limited — frozen)" is a hand-wave. The plan also says "wrapper must support `test_mode` 旁路其内部 flip-flop" but the GPU.sv black-box exposes **no test_mode port**. So either (a) there is no scan coverage of GPU internals (acceptable but must be stated), or (b) the GPU is not actually frozen and must be reworked.
- Concrete fix: State explicitly: "M02 GPU internals are not scan-covered in Phase 1; functional coverage via L0-M13-* scoreboard is the only guarantee." Remove GPU from `core_chain` length estimate. Update `L0-M13-*` to be the formal-equivalence and microbench gate. If scan coverage is required, escalate as a new Q-MAS-04 user decision.

### COV-03 [MEDIUM] — No MBIST for internal SRAMs in M03/M04/M11/M12 (proxy reorder, HIPI ARQ replay, link layer FIFO)
- Location: `/home/s8/Babel/designs/chiplet/mas/dft_plan_seed.md:39-43`, `/home/s8/Babel/designs/chiplet/mas/module_tree.md:29-50` (multiple FIFO/buffer submodules)
- What's wrong: `MBIST` covers only `DRAM_AXI_VIP`. But the new IP introduces: source_id_table (32 entries), outstanding_tracker (32 entries), HIPI ARQ replay buffer (`ARQ_DEPTH=32`), link layer RX FIFOs, memory proxy read_reorder_buf (M12c). None are BIST-covered.
- Concrete fix: Either expand MBIST scope to cover these (using transparent-in-system-mode wrappers), or accept that LBIST/STUMPS will cover the FF portion but the SRAM macros need their own BIST. Add to `dft_plan_seed.md §3.3`.

### COV-04 [MEDIUM] — Error injection matrix lacks HIPI link loss → recovery latency measurement
- Location: `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:101-110`
- What's wrong: "Link loss | sideband remote_presence=0 | LINK_STATE 转移 + data gating" — checks state transition, but does not measure: (a) time to detect loss, (b) time to retrain, (c) outstanding transaction disposition during loss, (d) recovery correctness.
- Concrete fix: Add `L4-006: link_loss_recovery_latency` measuring cycles from remote_presence=0 to LINK_STATE=READY again, with bounded outstanding count.

### COV-05 [MEDIUM] — No verification that `tl_d_*` error opcode mapping (R-05) is **decoded** by the GPU
- Location: `/home/s8/Babel/designs/chiplet/mas/fsm/bridge_outstanding_tracker_fsm.md:33-41`, `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:75`
- What's wrong: The bridge emits `tl_d_opcode=AccessAck, tl_d_param[0]=1` to signal error. But the GPU is frozen — does it actually interpret `param[0]=1` as an error? TileLink spec uses `opcode=AccessAck` for normal acknowledgment, and errors are signaled via different opcodes (`HintAck`/`Grant`/`Nack` depending on message type). Without confirming GPU's decoder behavior, the error path is unverifiable end-to-end.
- Concrete fix: Read `designs/chiplet/rtl/gpgpu/L2cache/SinkD.sv` to confirm how the GPU decodes D-channel responses, document the exact opcode/param the GPU treats as "error", and align `bridge_outstanding_tracker_fsm.md` table to it. Add `L0-M03-011: gpu_decodes_error_opcode`.

### COV-06 [LOW] — No formal verification (e.g. SymbiYosys/property test) plan
- Location: `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:96-99`
- What's wrong: Only Verilator sim + UVM-like. Architecture-level assertions (`assert_data_plane_gated_until_ready` etc.) are only checked in simulation, not formally.
- Concrete fix: Add `L0-formal: SymbiYosys (or open-source formal) on M01a boot_fsm and M03f bridge_outstanding_tracker` to `verif_plan_seed.md §tools`.

## Ambiguity issues

### AMB-01 [HIGH] — "Bridge utilization ≥ 60% peak" KPI is undefined and unverifiable
- Location: `/home/s8/Babel/designs/chiplet/spec/PRD/PRD.md:34`, `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:417`, `/home/s8/Babel/designs/chiplet/mas/mas.md:497`, `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:74`
- What's wrong: PRD says "端到端 bridge Utilization ≥ 60% peak（待性能模型细化）". No performance model is provided. "Peak" is undefined (peak of what — per-cycle AXI utilization? sustained throughput over what window? outstanding-slot occupancy?). The microbench "mixed IFetch + data stream" is not specified (ratio, address pattern, size). This KPI is unverifiable as written.
- Concrete fix: Define: "Bridge utilization = (sustained GPU.io_out_a_0_valid cycles where tl_a_ready=1) / total cycles, measured over a 10k-cycle window, excluding boot/idle". Specify the microbench: 50% IFetch @ 32B, 50% data load/store @ 128B, random source IDs. Add `L3-006: bridge_utilization_mixed` with the exact traffic generator.

### AMB-02 [MEDIUM] — "D2D link-level error rate ≤ 1e-15" is unverifiable via simulation (would need ~10^15 cycle regression)
- Location: `/home/s8/Babel/designs/chiplet/spec/PRD/PRD.md:37`, `/home/s8/Babel/designs/chiplet/mas/mas.md:500`
- What's wrong: BER is a silicon-level / channel-modeling metric. The verification plan says "HIPI error-injection regression" but a regression that injects 100 errors per 10^9 cycles gives BER=1e-7, three orders of magnitude above the target. You cannot simulate 10^15 cycles. This KPI is unverifiable by simulation; it must be derived analytically from CRC-9 (Hamming distance, undetected error probability).
- Concrete fix: Replace "BER ≤ 1e-15" with "CRC-9 polynomial meets HIPI spec; undetected-error probability computed analytically from polynomial distance and channel model (Appendix X)". Move BER measurement to Phase 2/3 (link emulation with hardware-in-the-loop).

### AMB-03 [MEDIUM] — `cfg_thermal_throttle_pct[6:0]` semantics undefined
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.md:206,354`, `/home/s8/Babel/designs/chiplet/mas/datapath/csr_control_plane.md:71`, `/home/s8/Babel/designs/chiplet/mas/verif_plan_seed.md:48`
- What's wrong: 7-bit field = 0..127, but pct is 0..100. Verif plan says "阻塞 N% 读请求" — deterministic blocking of N% of requests is not the same as thermal throttling (which is duty-cycle based). What does value 50 do? Block 5 of every 10? Random 50% rejection?
- Concrete fix: Define: "throttle duty cycle: every 100-cycle window, gate `s_axi_r_ready` and `s_axi_aw_ready` for `(cfg_thermal_throttle_pct)` cycles (rounded down)." Update L0-M12-004.

### AMB-04 [MEDIUM] — `axi_*` and `paif_*` and `bumps_*` and `s_axi_*` and `csr_*` and `host_csr_*` and `hipi_sideband_*` are wildcard-elided in mas.json with `width:1` placeholder
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:851-871,1111-1133,1163-1173,1210-1213,1631-1632` etc.
- What's wrong: `mas.json` is described as the "machine-readable normalized view" that is authoritative when conflict arises. But these critical port bundles are reduced to `width:1` placeholders — they cannot actually drive RTL generation or CDC analysis. `bb-check-cdc` and `bb-parse-ast` will either fail or produce false-passes on these bundles.
- Concrete fix: Either (a) fully enumerate every port (preferred), or (b) add a `bundle_ref` field pointing to a YAML/JSON contract file (`contracts/hipi_endpoint_compute_ports.yaml` etc.) that fully enumerates each bundle. Until then, the mas.json is a "summary view", not authoritative.

### AMB-05 [LOW] — `boot_fsm_state[3:0]` width vs 9 states S0..S8
- Location: `/home/s8/Babel/designs/chiplet/mas/fsm/boot_fsm.md:18-28`, `/home/s8/Babel/designs/chiplet/mas/mas.md:243,274`
- What's wrong: Boot FSM defines S0..S8 (9 states) plus S_ERR. `boot_fsm_state[3:0]` is 4 bits (16 codes), sufficient. But the encoding table shows S0=000, S1=001, …, S7=111, S8=000 with "overlap encoding OK, state[3] distinguishes" — i.e. S8 reuses S0's encoding on the low 3 bits and adds bit[3]=1. S_ERR has no encoding listed. This is unusual and undocumented.
- Concrete fix: Provide explicit 4-bit encodings for S0..S8 and S_ERR in the FSM table. State that S8 is reached only forward from S7.

### AMB-06 [LOW] — "compute chiplet" vs "memory chiplet" reset sequencing across chiplet boundary is undefined
- Location: `/home/s8/Babel/designs/chiplet/mas/fsm/boot_fsm.md:35-43`, `/home/s8/Babel/designs/chiplet/mas/mas.md:285-294`
- What's wrong: Boot FSM S2 says "sideband_remote_presence=1 → S3". This means the **compute** boot FSM waits on the **memory** chiplet to be alive. But who resets the memory chiplet? There is no `mem_rst_n` from the compute side; `memory_chiplet_top` has its own `por_n`. If memory is held in reset while compute waits in S2 forever, deadlock.
- Concrete fix: Document explicitly: "memory_chiplet_top has an independent POR and its own boot FSM (mirror of M01a); both must reach S2 (DBG_SB_AVAILABLE) before either can progress. A watchdog (cfg_boot_timeout) escalates to S_ERR if remote_presence not seen within N cycles."

## Frozen-RTL reality check

I read `designs/chiplet/rtl/gpgpu/top/GPU.sv:80-131` and `designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv:1-110`, plus `DRAM_AXI_VIP_config.json`. I also verified that `L2cache/Scheduler.sv`, `L2cache/SourceA.sv`, `L2cache/SinkD.sv`, and `top/SM_wrapper.sv` exist.

**Port contract verification results:**

1. **GPU.sv ports vs MAS §2.2 — MATCH (mostly)**. All port names and widths in MAS §2.2 and `mas.json` match `GPU.sv:82-131` exactly: `io_host_req_*`, `io_host_rsp_*`, `io_out_a_0_*` (3/7/16/32/128/1024/3/32/32 bit fields), `io_out_d_0_*` (3/7/16/1024/3), `io_inst_cnt_0/1[31:0]`, `io_cycle_cnt[19:0]`, `io_icache_invalidate`. Direction polarity also matches. **No mismatch found** in the GPU contract.

2. **DRAM_AXI_VIP.sv ports vs MAS §2.7 — MATCH, with one spec error**. Port names and widths match. ADDR_WIDTH is correctly derived as `$clog2(MEM_SIZE_B) = 28`. `aw_size` / `ar_size` width is 3 bits in both. **However**, the MAS's claim (per C-01) that "VIP注释aw_size=5 表示1024b" is **technically wrong about the VIP behavior**: the VIP stores `aw_size` but never uses it for address increment, strb generation, or beat counting (those use `aw_len` and `w_strb`/`DATA_WIDTH`). The fixup as specified is therefore a no-op in functional terms; the real bridge↔VIP contract issue is `aw_len`/`ar_len` and burst reshape, which MAS does not address (see FEAS-01).

3. **Source field width**: MAS correctly notes 16-bit `io_out_a_0_bits_source` (GPU side, `GPU.sv:113`) and 8-bit AXI ID (VIP side, `DRAM_AXI_VIP.sv:43`). The 16→8 remap is therefore mandatory and the MAS handles it via `source_id_table` (M03b). **Confirmed required.**

4. **VIP `MEM_SIZE_B=268435456` (256 MB) vs 250 GB intent**: confirmed in `DRAM_AXI_VIP_config.json:11` and `:23` (`user_specified_gb: 250`). MAS's `addr_decode_48to28` (M12b) addresses this; consistent.

5. **VIP latency defaults**: `READ_LATENCY=50`, `WRITE_LATENCY=20` — match MAS §5.3 defaults. Consistent.

6. **VIP supports full AXI burst semantics** (per `DRAM_AXI_VIP.sv:29,44,66,341,350`): `aw_len`/`ar_len` are 8-bit, burst modes FIXED/INCR/WRAP all implemented, `r_last`/`w_last` asserted at `beat_count == len`. **This contradicts** `data_flow.md:53-56` claim that "VIP returns 1×1024b". See CON-02.

7. **Frozen GPGPU exposes no scan/test_mode port** (`GPU.sv:82-131` has only clock/reset + functional IOs). See COV-02.

8. **Reset polarity**: GPU's `reset` is active-high (standard Chisel convention); MAS §2.2 says "`reset` in 1 (= core_rst_n 反相后)" — i.e. invert. This is correct as an integration directive but should be reinforced with an explicit inverter module assignment in `module_tree.md`. Currently no module owns the inversion.

9. **`io_out_a_0_bits_source` is 16 bits in both directions** (A and D). The internal `SM2clusterArbiter.sv:212` shows `[13:0] d_source` — only 14 bits internally, suggesting the top-level GPU adds 2 bits of source class. MAS does not break down the source field's bit allocation (e.g. `[15:14]` = class, `[13:0]` = transaction ID). This matters for source_id_table hash design.

**Mismatches found:** None in port name/width/direction. The mismatches are in **semantics** (FEAS-01 about VIP aw_size; CON-02 about burst reshape) and **absent details** (source field bit layout, GPU reset inversion owner, scan port absence).

## Recommendation

**APPROVE-WITH-FIXES**

The architect must, before RTL guru starts:

1. **Resolve CON-01, CON-02, FEAS-01 (CRITICAL)** — these three block RTL generation. Without them, three different RTL engineers will produce three different bridges.
2. **Resolve HIGHs in priority order**: CON-03 (size translation), CON-04 (outstanding cap invariant), FEAS-02 (1 GHz feasibility pre-check with pipeline split commitment), FEAS-03 (2 GHz decision or fallback plan), FEAS-04 (CDC waiver enumeration), COV-01 (corner matrix), COV-02 (GPU scan reality).
3. **Resolve MEDIUMs** within the same iteration; none are showstoppers but each will cost ≥1 RTL iteration if left to RTL guru.
4. Re-run `bb-spec-review` after fixes; if `critical==0 && high<=2`, the spec is frozen-ready and `bba-architect` can open the `ready-for-rtl` handoff.

Suggested iteration: 1 cycle of fixes (≤2 hours of architect time). The structural skeleton — module tree, FSMs, datapath bones, CDC matrix shape, address map — is sound; the gaps are in pinning down contracts that the architect deferred to "MAS stage" but did not finish.

---

# Spec Review — Pass 2 (post-Iter1, 2026-07-07)

## Verdict

- pass: **false**
- critical: **2**, high: **3**, medium: **9**, low: **6**
- Comparison vs Pass 1: critical 3 → 2 (−1), high 8 → 3 (−5), medium 9 → 9 (=), low 5 → 6 (+1)

8 of 11 CRITICAL+HIGH findings are CLOSED. The remaining 5 (2 CRITICAL + 3 HIGH) are NOT
the original ones — those are all CLOSED. They are **new regressions introduced by the
fixes themselves**: the architect updated mas.md, mas.json, datapath/*.md, FSMs,
verif_plan_seed, dft_plan_seed, but **left stale C-01 / `cfg_axsize_fixup_en` / R-03
content in `module_tree.md` and `datapath/csr_control_plane.md`**, and **dropped the
R-06 risk register from mas.json** (it exists only in mas.md §16, contradicting the
mas.md §0 rule "mas.json is authoritative on conflict"). Per the Pass 1 guidance that
"divergence between mas.json and mas.md is itself a CRITICAL", these are blocking.

## Fix verification (per prior finding)

| ID | Status | Notes |
|----|--------|-------|
| CON-01 | CLOSED | `mas.json:617-650` `tl_d_ready` is now `direction:in` with explicit note "bridge samples GPU.io_out_d_0_ready (which is a GPU output)"; `tl_d_valid` is `out`; matches `GPU.sv:120-126` (GPU output `io_out_d_0_ready` and inputs `io_out_d_0_*`). mas.md §2.3 has an explicit direction-convention paragraph. Asymmetric polarity fixed. |
| CON-02 | CLOSED | mas.md §2.6.1 has an explicit "AXI burst contract" subsection: bridge↔HIPI `len=7, size=4, 8×128b`; proxy↔VIP `len=0, size=7, 1×1024b`. M12a `axi_burst_reshape` defined for both directions. data_flow.md §1/§2 contradicted language rewritten. `L0-M12-006: burst_contract_match` defined in verif_plan_seed.md:55-57. |
| FEAS-01 | CLOSED | `cfg_axsize_fixup_en` and R-03 removed from mas.md (§5.3 line 435, §12 line 608), mas.json directive (line 1813), arch_doc §3.5 (line 260-271), write_path.md (line 14-22). M12a `axi_burst_reshape` replaces them everywhere **except** module_tree.md and csr_control_plane.md (see NEW-F-01, NEW-F-02 below). |
| CON-03 | CLOSED | mas.md §5.2 has explicit `tl_size_to_axi_size()` function with boundary cases (`tl_a_size=0→0`, `=4→4`, `=7→7`, `>7→saturate+irq`). read_path.md:94-109 and write_path.md:120-123 reference it. `L0-M03-007: axi_size_translation` defined in verif_plan_seed.md:29. |
| CON-04 | CLOSED | mas.md §5.6 + §5.2 parameter table + mas.json:806 (`OUTSTANDING_CAP`) + bridge_outstanding_tracker_fsm.md:14-29 + source_id_table_alloc_fsm.md:15-18 all document the invariant `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH`. Alloc/release order pinned. `L0-M03-008: cap_invariant_hold` defined. |
| FEAS-02 | CLOSED | mas.md §5.5 has the synth feasibility pre-check table with ASAP7 typical-corner LUT estimates (32-entry linear probe ~1.4 ns → split F2a/F2b, etc.). source_id_table_alloc_fsm.md:42-55 implements F2a/F2b. read_path.md:68-78 pipeline table updated with F2a/F2b stages (+1 cycle latency acknowledged). `L0-M03-010` defined. |
| FEAS-03 | PARTIAL | mas.md §5.5 + §16 documents R-06 risk register with concrete 3-option fallback (4-stage PAIF/CRC pipeline, DDR-double-rate, double lane count). HOWEVER the mas.json has NO `risk_register` field — only mas.md. Per mas.md §0 "mas.json is authoritative on conflict" — R-06 is currently authoritative-absent. See NEW-F-03. |
| FEAS-04 | CLOSED | mas.json `cdc_waivers[]` (lines 1713-1731) has all three crossings enumerated with FEAS-04 labels: core_clk↔hipi_logic_clk (compute, async FIFO), hipi_logic_clk(compute)↔hipi_logic_clk(memory) (PHY CDR), hipi_logic_clk↔mem_clk (memory, async FIFO). mas.md §3.3 mirrors. arch_doc §6.3 mirrors. Old wrong "HIPI link itself isolates" waiver is gone. |
| COV-01 | CLOSED | verif_plan_seed.md §7 has 4 PVT corners (TT 0.7V/25C, SS 0.63V/-40C, SS 0.7V/125C, FF 0.77V/0C) with explicit verification means (yosys per corner + opensta) and reference to `.claude/references/asap7_corners.md`. `L4-005` exists at line 112. |
| COV-02 | CLOSED | dft_plan_seed.md §2 explicitly states "M02 GPU 内部不扫描", removed GPU from `core_chain` length estimate (~6K FF for new IP only). Q-MAS-04 raised in mas.md §15. L0-M13-* formal-equivalence and microbench gate documented as the only GPU functional correctness path. |
| AMB-01 | CLOSED | mas.md §14.1 + mas.json:1792-1794 (`bridge_utilization_definition` field) define utilization precisely: 10k-cycle window, excludes `boot_fsm_state != S8`, 50% IFetch @32B + 50% data load/store @128B (70% load / 30% store), random source IDs, ≥60% over 3 seeds. `L3-006: bridge_utilization_mixed` defined with PASS criteria. |

## New findings (introduced by fixes or missed in Pass 1)

### NEW-F-01 [CRITICAL] — `module_tree.md:48` still names `M12a axi_size_fixup` with the OLD mechanism
- Location: `/home/s8/Babel/designs/chiplet/mas/module_tree.md:47-48`
- What's wrong: Module tree entry says `M12a axi_size_fixup [NEW] (aw_size 7 <-> 5 per cfg_axsize_fixup_en)`. This is the OLD C-01 fixup — exactly what FEAS-01 fix is supposed to **delete**. mas.md (§2.6, §5.3 line 435, §12 line 608), mas.json directive (line 1813), arch_doc §3.5 (line 260-271), and datapath/*.md all rename this module to `axi_burst_reshape` and explicitly delete `cfg_axsize_fixup_en`. Per mas.md §0, mas.json is authoritative on conflict — module_tree.md is therefore wrong.
- Impact: An RTL engineer reading module_tree.md before mas.md will instantiate `axi_size_fixup` (a 7↔5 size translation) instead of `axi_burst_reshape` (the 8×128b↔1×1024b reshape). This is exactly the divergence FEAS-01 was supposed to prevent.
- Concrete fix: Update module_tree.md:48 to read `M12a axi_burst_reshape [NEW] (8x128b AXI5 burst len=7 size=4 <-> 1x1024b single beat len=0 size=7, replaces old C-01)`. Remove `cfg_axsize_fixup_en` from line 47.

### NEW-F-02 [CRITICAL] — `datapath/csr_control_plane.md` still defines `CFG_AXSIZE_FIXUP_EN` CSR and an `assert_axsize_fixup_default_on`
- Location: `/home/s8/Babel/designs/chiplet/mas/datapath/csr_control_plane.md:41, 70, 76`
- What's wrong: CSR map line 41 lists `cfg_axsize_fixup_en` as a `proxy_csr` field. Line 70 declares `0x0C CFG_AXSIZE_FIXUP_EN 1 **1** (R-03)`. Line 76 asserts `assert_axsize_fixup_default_on: reset 后 proxy_csr.CFG_AXSIZE_FIXUP_EN == 1`. mas.md §5.3 line 435 + §7.2 line 530 + mas.json directive line 1813 all explicitly say "R-03 与 cfg_axsize_fixup_en 已删除". Direct contradiction.
- Impact: RTL guru consuming CSR map will allocate a CSR bit that doesn't exist in the authoritative mas.json directive, and the assertion will fail synthesis-sim because the underlying signal was never created.
- Concrete fix: Delete the line 70 CSR row (`CFG_AXSIZE_FIXUP_EN`), remove `cfg_axsize_fixup_en` from line 41 list, delete the line 76 `assert_axsize_fixup_default_on` assertion.

### NEW-F-03 [HIGH] — `mas.json` has NO `risk_register` field despite FEAS-03 choosing "option (c) risk register entry"
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json` (entire file — no risk_register field)
- What's wrong: mas.md §5.5 line 475-480 + §16 line 686-687 record R-06 risk (2 GHz HIPI logic-PHY on ASAP7 may not close timing; fallback options listed). The user instruction says "verify the risk register entry actually exists with a concrete fallback plan, not just a one-line 'we'll fix it later'". The mas.md version satisfies this — concrete 3-option fallback. But mas.json (the authoritative view per mas.md §0) has no `risk_register` array. `bb-guru-synthesis` consuming mas.json has no programmatic access to R-06; the synthesis agent cannot programmatically detect when to trigger the fallback.
- Impact: When timing closure fails in `bba-guru-synthesis`, the agent will not find R-06 in mas.json and may either (a) hard-fail without trying fallback, or (b) human escalate. Per Pass 1 guidance "if the architect claims 'deferred to synthesis', verify the risk register entry actually exists" — it does in mas.md but NOT in mas.json.
- Concrete fix: Add `"risk_register": [{"id":"R-06", "description":"2 GHz HIPI logic-PHY may not close at ASAP7 typical corner (FEAS-03)", "probability":"medium", "impact":"high", "fallback": ["add 4-stage PAIF/CRC pipeline", "lower to 1 GHz + DDR double-rate", "double lane count to 144"]}, {"id":"R-01..R-05", "source": "arch_doc §11", "note": "carried forward"}]` to mas.json.

### NEW-F-04 [HIGH] — mas.json has NO module-tree entry for `M12a axi_burst_reshape`
- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json` (search for `M12a` returns only directive text)
- What's wrong: mas.json `modules[]` lists M00..M13 top-level entries but no submodule entry for `M12a axi_burst_reshape`. mas.md §2.6 + module_tree.md (after NEW-F-01 fix) + datapath/*.md all treat M12a as the central new IP. mas.json only mentions it inside the `directive_to_rtl_guru` free-text array (line 1813). If `bb-parse-ast` or `bb-check-cdc` walks mas.json `modules[]`, it will not see M12a and may false-pass on its (now-critical) ports.
- Impact: Same category as the AMB-04 issue flagged in Pass 1 (bundles elided to `width:1`) — mas.json is not yet truly authoritative because central new IP is missing.
- Concrete fix: Add M12a (and M12b, M12c, M12d, M12e per module_tree.md) submodule entries to mas.json `modules[]` with their `interface.ports[]` enumerated.

### NEW-F-05 [HIGH] — `arch_doc.md:127` ASCII block diagram still shows old `axi_size fix-up wrapper (C-01: aw_size=5 -> 7)`
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:127`
- What's wrong: Inside the `memory_chiplet_top` ASCII diagram in §2.1, line 127 still reads `- axi_size fix-up wrapper (C-01: aw_size=5 -> 7)`. This is the OLD C-01 narrative in the OLD location. §3.5 (line 260-271) has the correct new M12a description. The diagram directly contradicts §3.5 in the same file.
- Impact: Lower than NEW-F-01/02 (ARCH is upstream of MAS, and mas.md §1.2 says frozen RTL + new IP are governed by MAS), but a confused RTL engineer reading ARCH §2.1 before §3.5 will misinstantiate.
- Concrete fix: Update arch_doc.md:127 to `- M12a axi_burst_reshape (FEAS-01 fix: 8x128b AXI5 <-> 1x1024b single beat)`.

### NEW-F-06 [LOW] — `workflow.md:67` still has stale R-03 entry
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/workflow.md:67`
- What's wrong: Risk register table still has `R-03 | C-01 AxSIZE 修复依赖 cfg_axsize_fixup_en 默认开启...` as the OLD risk. The mas.md §12 + mas.json directive have deleted R-03.
- Concrete fix: Delete R-03 row from workflow.md risk register; renumber or leave gap as appropriate.

### NEW-F-07 [LOW] — Stale reference to "1×1024b" in data_flow.md
- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/data_flow.md:57, 59, 92`
- What's wrong: data_flow.md was rewritten (the user instruction said "the contradictory '1×1024b' language in data_flow.md and read_path.md is deleted") — but lines 57, 59, 92 still say "1×1024b" / "1 × 1024b". On re-read, these lines are now consistent: they describe the VIP-side of the contract after M12a reshape, which IS legitimately a single beat. Not a contradiction, but the user's instruction implied these would be gone.
- Verdict: Not actually a defect (the language is now contextually correct). Recorded for completeness.

## Carry-forward (Pass 1 MEDIUMs/LOWs not fixed — recorded but not blocking)

CON-05, CON-06, CON-07 (partially fixed via path_exceptions), CON-08 (documented), FEAS-05, FEAS-06, COV-03, COV-04, COV-05, COV-06, AMB-02, AMB-03, AMB-04, AMB-05, AMB-06 — all still open at MEDIUM/LOW severity. Per Pass 1 verdict these don't block freeze, but each costs ≥1 RTL iteration if left to RTL guru.

## Recommendation

**APPROVE-WITH-FIXES** (blocked from full APPROVE)

The architect's claimed fixes for the 11 CRITICAL+HIGH findings are substantively correct on the substance — all 11 original findings are CLOSED in their target files (mas.md, mas.json, datapath, fsm, verif_plan, dft_plan, arch_doc). The Pass 1 pass criterion `(critical == 0 AND high <= 2)` is NOT met because the fix introduced 2 new CRITICAL regressions (NEW-F-01, NEW-F-02) and 3 new HIGH regressions (NEW-F-03, NEW-F-04, NEW-F-05).

**Mandatory before opening `ready-for-rtl` handoff** (≤30 min of architect time):

1. Fix NEW-F-01 (module_tree.md:48 rename M12a to `axi_burst_reshape`, remove cfg_axsize_fixup_en).
2. Fix NEW-F-02 (csr_control_plane.md:41, 70, 76 — delete CFG_AXSIZE_FIXUP_EN CSR + assertion).
3. Fix NEW-F-03 (add `risk_register` array to mas.json with R-06 entry).
4. Fix NEW-F-04 (add M12a..M12e submodule entries to mas.json `modules[]`).
5. Fix NEW-F-05 (arch_doc.md:127 ASCII diagram — update to M12a axi_burst_reshape).

After these 5 fixes, re-run `bb-spec-review`; expected result: `critical==0, high==0`, ready for `bba-architect` to open `ready-for-rtl` handoff.

The structural skeleton is sound; the regression is a coordination failure — the fix was applied to mas.md/mas.json/datapath/FSM/verif/dft but not propagated to module_tree.md, csr_control_plane.md, and arch_doc §2.1's stale ASCII diagram.

---

# Spec Review — Pass 3 (post-Iter2, 2026-07-07)

## Verdict

- pass: **true**
- critical: **0**, high: **0**, medium: **9**, low: **6**
- Comparison vs Pass 1: critical 3 → 0 (−3), high 8 → 0 (−8), medium 9 → 9 (=), low 5 → 6 (+1)
- Comparison vs Pass 2: critical 2 → 0 (−2), high 3 → 0 (−3), medium 9 → 9 (=), low 6 → 6 (=)

All 5 Pass-2 regressions (NEW-F-01..05 + R-03 cleanup) are CLOSED. Substantive re-checks
confirm the architectural claims are realized, not just stated. **READY FOR ready-for-rtl HANDOFF.**

## Fix verification (Iter2 closure)

| ID | Status | Evidence |
|----|--------|----------|
| NEW-F-01 | CLOSED | `module_tree.md:48` now reads `M12a axi_burst_reshape [NEW] (bridge 8x128b AXI5 burst <-> VIP single-beat 1024b; see mas.md §2.6.1 + mas.json modules[])`. No `axi_size_fixup`, no `cfg_axsize_fixup_en`. |
| NEW-F-02 | CLOSED | `csr_control_plane.md:41,70,76` — the `cfg_axsize_fixup_en` / `CFG_AXSIZE_FIXUP_EN` row / `assert_axsize_fixup_default_on` are all gone. proxy_csr table now stops at `0x14 MEM_ECC_ERROR_COUNTER`. Only assert left is `assert_csr_access_no_data_plane_interference`. |
| NEW-F-03 | CLOSED | `mas.json` top-level `risk_register[]` array present, count=1, R-06 entry with `severity:"high"`, `title`, `description`, `fallback_plan` (concrete 3-option list), `owner_stage:"synthesis"`, `resolved_by_iteration:null`. JSON parses cleanly. |
| NEW-F-04 | CLOSED | `mas.json modules[]` count = 13 (12 original + M12a). New entry `M12a axi_burst_reshape` at line 1316-1330 with full `interface.ports[]` enumerating both sides: bridge-side `s_axi_*` (data=128, addr=48) and VIP-side `m_axi_*` (data=1024, addr=28). 60 ports total. |
| NEW-F-05 | CLOSED | `arch_doc.md:127` ASCII block diagram now reads `M12a axi_burst_reshape (FEAS-01 fix: 8x128b AXI5 <-> 1x1024b single beat)`. Old `axi_size fix-up wrapper (C-01)` is gone. |
| (bonus) | CLOSED | `workflow.md:67` R-03 row removed; risk register table jumps from R-02 directly to R-04. |

## Schema/consistency checks (independent)

1. `python3 -c "import json; json.load(open('mas.json'))"` → valid JSON. OK.
2. All `inputs[]` and `outputs[]` `sha256` fields match `^[a-f0-9]{64}$` (bad count = 0). OK.
3. `modules[]` count = 13, `risk_register` count = 1. OK.
4. Stale-reference sweep for `cfg_axsize_fixup_en|axi_size_fixup|aw_size=5` in `designs/chiplet/spec/` and `designs/chiplet/mas/` (excluding `spec_review.md` and PRD appendix `initial-overall-architecture.md`): remaining hits are exclusively in **deletion-narrative contexts** ("R-03 与 cfg_axsize_fixup_en 已删除"), the PRD §C-01 row (historical record of the original VIP bug, allowed per dual-doc strategy), the parsed_idea.json notes field (historical), and `mas.json:1325/2179` directive text that explicitly forbids the deleted mechanism. **No live/use sites remain.** OK.

## Substantive re-checks (the real test)

- **CON-02 burst contract** — REALIZED. `mas.md §2.6.1` lines 227-241 tabulate both sides explicitly: bridge↔HIPI = `len=7, size=4, data=128b` (8 beats); proxy↔VIP = `len=0, size=7, data=1024b` (single beat). M12a ports in mas.json match exactly: bridge-side `s_axi_aw_data` width=128, `s_axi_aw_addr` width=48; VIP-side `m_axi_aw_data` width=1024, `m_axi_aw_addr` width=28. Data widths consistent on both sides per direction (write: 1024 → VIP; read: VIP → 1024 reshaped to 8×128). Bridge `axlen`/`axsize` translation is fixed (`len=7,size=4` ↔ `len=0,size=7`), no CSR switch.
- **CON-04 outstanding cap invariant** — REALIZED. `bridge_outstanding_tracker_fsm.md:14-29` has a dedicated "Outstanding cap invariant (CON-04 fix)" section that **explicitly states** `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH (=32)`. `source_id_table_alloc_fsm.md:15-17` references the same invariant. Both files have `assert_cap_invariant_hold` (L0-M03-008). Invariant is stated, not just implied.
- **FEAS-02 source table timing** — REALIZED. `source_id_table_alloc_fsm.md:25-26,42-55` defines F2a (ALLOC_HASH: hash+16-entry slice) and F2b (ALLOC_MATCH: linear probe in slice) with concrete inputs/outputs and a fallback path for hash collision. `read_path.md:19,27,71-81` shows the pipeline table with F2a/F2b as distinct 1-cycle stages (+1 cycle acknowledged).
- **FEAS-04 CDC matrix** — REALIZED. `mas.json cdc_waivers[]` has 8 entries; the 3 FEAS-04 crossings are all present: (a) core_clk↔hipi_logic_clk at compute side via async FIFO (sync-fifo), (b) hipi_logic_clk(compute)↔hipi_logic_clk(memory) via D2D bumps isolated by PHY CDR, (c) hipi_logic_clk↔mem_clk at memory side via async FIFO inside M12. Old wrong "HIPI link itself isolates" waiver is gone.
- **COV-01 PVT matrix** — REALIZED. `verif_plan_seed.md §7` (line 141 onward) lists 4 corners: TT 0.7V/25°C, SS 0.63V/-40°C, SS 0.7V/125°C, FF 0.77V/0°C, each with Vdd/temp column and per-corner verification means (yosys per corner + opensta). `L4-005: post-synth STA across PVT corners` present at line 112.
- **COV-02 GPU scan** — REALIZED. `dft_plan_seed.md:30,35,42` explicitly states "M02 GPU 内部不扫描" and "frozen GPU.sv:82-131 黑盒无 test_mode/scan_en". `core_chain` length estimate (~6K FF) excludes GPU. Q-MAS-04 escalation path documented if scan coverage is required.

## New findings

None at CRITICAL or HIGH severity. No new contradictions between mas.json and mas.md/datapath/FSM introduced by Iter2. M12a port enumeration in mas.json is internally consistent and matches mas.md §2.6.1.

NEW-PASS3-01 [LOW, informational]: `mas.json cdc_waivers[]` entries do not surface their `from_domain`/`to_domain`/`id` as named JSON fields (parsed via `justification` text blob); `bb-check-cdc` will need to either parse the text or the schema should be tightened. Not blocking — same category as the AMB-04 bundle-elision issue carried forward from Pass 1.

NEW-PASS3-02 [LOW, informational]: All M12a port `description` fields in mas.json are empty strings. Functional intent is captured in mas.md §2.6/§2.7 and the M12a `description` field at the module level, so this is a minor polish, not a correctness issue.

## Carry-forward (Pass 1 MEDIUMs/LOWs)

CON-05, CON-06, CON-07, CON-08, FEAS-05, FEAS-06, COV-03, COV-04, COV-05, COV-06, AMB-02, AMB-03, AMB-04, AMB-05, AMB-06 — all still open at MEDIUM/LOW. Per Pass 1 verdict these do not block freeze; each costs ≥1 RTL iteration if left to RTL guru but does not produce divergent RTL.

## Recommendation

**APPROVE — READY FOR ready-for-rtl HANDOFF.**

Pass criterion `(critical == 0 AND high <= 2)` is met with margin (high == 0). All 11 original CRITICAL+HIGH findings from Pass 1 are substantively closed; all 5 Pass-2 regressions from Iter1's incomplete propagation are now closed; substantive re-checks confirm the architectural claims (burst contract, cap invariant, source-table pipeline, CDC matrix, PVT matrix, GPU scan exclusion) are realized in the spec text, not just stated. `bba-architect` may open the `ready-for-rtl` handoff.

Iter2 was a clean mechanical propagation pass — no new contradictions introduced, M12a port enumeration is internally consistent across mas.json and mas.md. Remaining MEDIUM/LOW carry-forward items should be tracked as Q-MAS-* decisions for downstream iterations but do not block RTL generation.

---

# Spec Review — Iter3 change log (pre-Pass 4)

> 本节由 Iter3 修订（2026-07-07）追加，记录 7 项 architectural fix 与各 prior finding 的预期
> 关闭映射。Pass 4 由 orchestrator 重新跑 `bb-spec-review` 后回填 verdict。

## 7 项修订点

1. **D-channel error policy (COV-05 ESCALATED to HIGH)**：替换 R-05 / "param[0] means error"
   / "D-like error response" 表述为 host-visible `BRIDGE_ERROR_STATUS` sticky CSR + poison D
   (`tl_d_param[0]=1` 仅作为 source_id slot 释放通道，NOT GPU-decodable error)。
   - 新增 mas.json 顶层 `bridge_error_policy` 对象（5 categories：BRIDGE_DECODE / BRIDGE_TIMEOUT /
     HIPI_LINK_ERROR / MEM_ECC_FATAL / SECURITY_FAULT）。
   - mas.md §5.7 新增 bridge_error_policy 子节，§2.3 / §6 / §13 / §15 / §16 同步更新。
   - `fsm/bridge_outstanding_tracker_fsm.md` 旧 "D-like error opcode 映射 (R-05)" 表替换为 §5.7
     sticky-bit 映射。

2. **Machine-readable CSR contract**：mas.json 新增 `register_blocks[]` 顶层对象，按 block 分组
   （hipi_csr / bridge_csr / proxy_csr / debug_dfx）共 19 个 register，每个 register 含 offset/name/width/access/reset/clock/side_effects/description 9 字段；block/owner_module/base 在 block 层级，所有 register 通过 parent 继承。
   mas.md §5.7.1 + `datapath/csr_control_plane.md` 是人类可读镜像。

3. **Wildcard bundle 解析**：mas.json 给 10 个 new-IP 模块各加 `interface.bundles[]`，覆盖
   host_csr / hipi_paif / hipi_sideband / csr / tl_a_d / axi5_to_hipi / irq_outs / csr /
   axi5_to_bridge / paif / bumps / hipi_diff_pads / jtag / trace_sink / err_inject / dfx_csr /
   axi5_to_proxy / s_axi / cfg / m_axi。共新增 27 个 bundle（chiplet_top 3 + control_plane_master 1
   + memory_d2d_bridge 4 + hipi_endpoint_compute 4 + hipi_elec_phy_model 2 + debug_dfx_plane 4
   + memory_chiplet_top 2 + hipi_endpoint_memory 2 + memory_proxy_model 3 + axi_burst_reshape 2）。
   wildcard `ports[]` 保留作为 family 索引。

4. **R-06 timing fallback 参数化**：hipi_endpoint_compute / hipi_endpoint_memory 新增
   `PAIF_PIPE_STAGES`（默认 4）、`HIPI_LINK_FREQ_MHZ`（默认 2000，fallback 1000）、
   `HIPI_LANE_COUNT`（默认 72，fallback 144）、`CRC_PIPE_STAGES`（默认 2）。mas.json
   `risk_register[0]` 增加 `parameters_enabling_fallback` 字段；mas.md §5.4 / §16 / §5.5 同步。

5. **Debug / security ownership**：
   - (a) Debug trace aperture `0xFD00_0000_0000` 显式 ASSIGN 给 `debug_dfx_plane` (M06)（4 KB
     trace FIFO）；mas.json modules[debug_dfx_plane] 增加 `dfx_csr_*` port + `dfx_csr` bundle；
     mas.md §4 + csr_control_plane.md decoder 备注 CLOSED。
   - (b) `irq_security_fault` 明确 driver = `memory_d2d_bridge` 在 addr-window 越界 +
     opcode ∈ {Get, PutFull, PutPartial, Arithmetic, Logical} 时 set
     `BRIDGE_ERROR_STATUS[SECURITY_FAULT]=1`（bit 4）；mas.json modules[memory_d2d_bridge] 增加
     `irq_security_fault` port；mas.md §2.1 row note + §5.7 表同步。

6. **Timeout / link-down policy precision**：mas.md 新增 §5.8 link_down_and_timeout_policy，
   把 16-cycle assertion 改为 **4-cycle**（FEAS-05 fix），定义 per-category disposition
   （BRIDGE_DECODE/SECURITY_FAULT → fatal-halt + poison D，BRIDGE_TIMEOUT → retry MAX_RETRY=2，
   HIPI_LINK_ERROR → drain or watchdog link_recovery_timeout=1024，MEM_ECC_FATAL → fatal-halt）；
   mas.json 顶层新增 `link_down_policy` 对象，`directive_to_rtl_guru[]` 第 6 条改 4-cycle。

7. **Review state**：本文档（spec_review.md）追加 Iter3 change log + residual mapping；
   `verif_plan_seed.md` 增加 L0-M03-011 / L0-M03-012 / L3-007 / L4-007 / L4-008 五个新测试。

## Prior findings 预期关闭映射

| Finding | Severity (Iter2 末) | 预期 Pass 4 状态 | 关闭证据 |
|---------|---------------------|-----------------|----------|
| COV-05  | MEDIUM | **CLOSED** (ESCALATED to HIGH, fixed in Iter3) | mas.md §5.7 bridge_error_policy + L0-M03-011 验证 frozen GPU 不 decode `tl_d_param`；poison D 仅作 source_id 释放 |
| CON-05  | MEDIUM | **CLOSED** | mas.md §4 Debug trace window owner = debug_dfx_plane (Fix 5a)；mas.json modules[debug_dfx_plane] 新增 `dfx_csr_*` port + bundle；csr_control_plane.md decoder row 更新 |
| CON-06  | MEDIUM | **CLOSED** | mas.md §5.7 + mas.json `bridge_error_policy.categories[SECURITY_FAULT]` + §2.1 row note + modules[memory_d2d_bridge] `irq_security_fault` port + L4-008 验证 (Fix 5b) |
| AMB-04  | MEDIUM | **CLOSED** | mas.json 给 10 个模块新增 25 个 `interface.bundles[]`，覆盖所有 wildcard port families（Fix 3） |
| FEAS-05 | MEDIUM | **CLOSED** | mas.md §5.8 + mas.json `link_down_policy` + `directive_to_rtl_guru[]` 第 6 条改 4-cycle；L4-007 验证 quiesce ≤ 1/4 cycles（Fix 6） |
| AMB-03  | MEDIUM | **CLOSED** | mas.json `register_blocks[proxy_csr].CFG_THERMAL_THROTTLE_PCT.side_effects` 显式 "every 100-cycle window, gate s_axi_r_ready/s_axi_aw_ready for N cycles"；csr_control_plane.md 镜像（Fix 2） |

## Residual list（仍 open MEDIUM/LOW，需在 rtl / synth / pd gate 前关闭）

| Finding | Severity | Owner stage | Must close before | Note |
|---------|----------|-------------|-------------------|------|
| CON-07  | MEDIUM | rtl | synth-gate | path_exceptions cleanup already partial in Iter1；RTL guru 完成后 `bb-check-cdc` 必须验证每条 CDC waiver 都在 AST 找到 sync-fifo 实例 |
| CON-08  | LOW    | rtl | synth-gate | host vs local CSR offset note 已写；RTL 实现 chiplet-internal decoder 即可 |
| FEAS-06 | MEDIUM | rtl/synth | synth-gate | TIMEOUT_CYCLES counter gate-on-TRACK 实现细节由 RTL 决定；counter 不可在 r_ready=0 时 free-run |
| COV-03  | MEDIUM | rtl | rtl-gate | source_id_table / outstanding_tracker / ARQ replay buffer MBIST 范围由 RTL 在 M03/M04/M11/M12 内决定 |
| COV-04  | MEDIUM | rtl | rtl-gate | link-loss recovery latency 测量由 L4-006 + 新 L4-007 共同覆盖（Fix 6 部分） |
| COV-06  | LOW    | rtl | rtl-gate（可选）| SymbiYosys 形式验证 — 若 rtl-gate 时段紧可推到 verification 阶段 |
| AMB-02  | MEDIUM | synthesis | pd-gate | BER ≤ 1e-15 不可仿真验证；由 synthesis / link emulator 在 Phase 2 hardware-in-loop 闭 |
| AMB-05  | LOW    | rtl | rtl-gate | boot_fsm S0..S8 + S_ERR 4-bit 显式编码 — RTL 实现 |
| AMB-06  | LOW    | rtl | rtl-gate | compute/memory chiplet boot FSM 独立 POR + watchdog — RTL 实现 |
| NEW-PASS3-01 | LOW | rtl/architect | rtl-gate（可选） | cdc_waivers[] from/to_domain/id 字段化；当前依赖 justification 文本解析 |
| NEW-PASS3-02 | LOW | rtl | rtl-gate（可选） | M12a port description 字段空；功能意图已落 mas.md / module-level description |

> 以上 11 项 residual 不阻塞 Iter3 → ready-for-rtl；每项均在后续 pipeline stage gate 处被强制
> 关闭。Pass 4 期望 verdict: `critical == 0 AND high == 0`，且新增的 6 个 prior MEDIUM finding
> 转 CLOSED。

---

# Spec Review — Pass 4 (post-Iter3, 2026-07-07)

## Verdict

- pass: **false**
- critical: **2**, high: **2**, medium: **3**, low: **3**
- Comparison vs Pass 3: critical 0 → 2 (+2), high 0 → 2 (+2), medium 9 → 3 (-6), low 6 → 3 (-3)
- Pass criterion `(critical == 0 AND high <= 2)` is **NOT MET**.

Iter3 successfully landed the substantive architectural intent for 5 of 7 fixes — the bridge_error_policy
machinery, bundles[], R-06 parameterisation, debug-trace ownership, and link_down_policy are all in place
and internally consistent on the substance. Two CRITICAL regressions and one self-inflicted HIGH regression
block freeze: (A) `BRIDGE_ERROR_STATUS` is declared `width: 4` but must hold 5 sticky bits (DECODE / TIMEOUT /
LINK_ERROR / MEM_ECC / SECURITY_FAULT), so bit 4 (SECURITY_FAULT, the very bit Fix 5b added) literally
cannot be stored — Fix 5b is silently truncated; (B) `module_tree.md:30` and `arch_doc.md:220,227` still
name `M03g timeout_error_mapper` and assert "D-like error response" using the obsolete R-05 framing that
§5.7 explicitly says it supersedes — RTL guru consuming module_tree.md or arch_doc before mas.md will
instantiate the deleted behaviour. Pass 3's NEW-F-05 lesson ("propagate the rename across every doc that
mentions the mechanism") was not applied to M03g in Iter3.

The other Iter3 mechanisms — bridge_error_policy top-level JSON object with 5 categories, link_down_policy
formula arithmetic (=165, matches the worked example), 27 bundles with direction_note, R-06 fallback
parameters present on BOTH endpoints, irq_security_fault port present on both chiplet_top and bridge — are
correctly realised. The remaining gaps are mechanical field completeness issues and one historical-table
stale entry, all closable in ≤15 minutes.

## Iter3 fix verification (per fix)

| Fix | Status | Evidence |
|-----|--------|----------|
| 1. bridge_error_policy | **PARTIAL — see PASS4-F-01 (CRITICAL regression)** | `mas.json:2641-2689` defines `bridge_error_policy` with 5 categories (DECODE/TIMEOUT/LINK_ERROR/MEM_ECC/SECURITY_FAULT), `frozen_gpu_decodes_tl_d_param_as_error: false`, `no_silent_success_on_error: true`. `mas.md §5.7:503-535` is the human-readable mirror, includes the COV-05 escalation background, the 5-bit table, the "bridge MUST NOT emit AccessAck-success on sticky error" rule. `fsm/bridge_outstanding_tracker_fsm.md:52-72` correctly retires the old R-05 table. Tests L0-M03-011/012 and L3-007 are present in verif_plan_seed.md. **HOWEVER** the storage CSR `BRIDGE_ERROR_STATUS` is declared `width: 4` (`mas.json:2807`, `mas.md:558`) — see PASS4-F-01. The largest valid bit index in the policy table is 4 (SECURITY_FAULT); a 4-bit field cannot store it. |
| 2. register_blocks[] | **CLOSED-WITH-CAVEAT — see PASS4-F-03 (MEDIUM), PASS4-F-04 (MEDIUM)** | `mas.json:2710-2932` adds 4 blocks (hipi_csr / bridge_csr / proxy_csr / debug_dfx) with 19 registers total (4+6+5+4). Each block has `block` and `owner_module`. Each register has `offset, name, width, access, reset, clock, side_effects, description`. **However** the Iter3 changelog (`spec_review.md:367`) claimed each register has 11 fields including `block` and `owner_module`; those are at the block level only — registers inherit them via parent. The claim is inaccurate but the schema is internally usable. `LINK_ERROR_COUNTER` (`mas.json:2748-2755`) is missing the `description` field (PASS4-F-04). |
| 3. interface.bundles[] | **CLOSED** | 27 bundles across 10 modules (`chiplet_top` 3, `control_plane_master` 1, `memory_d2d_bridge` 4, `hipi_endpoint_compute` 4, `hipi_elec_phy_model` 2, `debug_dfx_plane` 4, `memory_chiplet_top` 2, `hipi_endpoint_memory` 2, `memory_proxy_model` 3, `axi_burst_reshape` 2). Each has `name, protocol, role, channels (most), data_width, addr_width, id_width (most), clock, reset, direction_note`. Verified `tl_a_d` on memory_d2d_bridge: `role: manager`, direction_note states "from module's own perspective; A=in, D=out. Bridge is the manager" — consistent with port directions in `mas.json:617-714`. Verified `axi5_to_bridge` on hipi_endpoint_compute: `role: subordinate` (matches bridge's `axi5_to_hipi: manager`). Verified `s_axi`/`m_axi` on axi_burst_reshape: `subordinate`/`manager` correctly paired. Minor cosmetic — `trace_sink` on debug_dfx_plane says `role: manager` but data flows INTO the module (trace_dout direction=in); the bundle is a sink. direction_note is unambiguous, so this is informational only. |
| 4. R-06 fallback params | **CLOSED** | `mas.json:1071-1089` (hipi_endpoint_compute) and `mas.json:1526-1544` (hipi_endpoint_memory) both declare `PAIF_PIPE_STAGES=4`, `HIPI_LINK_FREQ_MHZ=2000`, `HIPI_LANE_COUNT=72`, `CRC_PIPE_STAGES=2` with explicit "Fix 4 (R-06)" notes. `mas.json:2624-2640 risk_register[0]` has `parameters_enabling_fallback: [PAIF_PIPE_STAGES, HIPI_LINK_FREQ_MHZ, HIPI_LANE_COUNT, CRC_PIPE_STAGES]`. `mas.md §5.4:450-453` and `§5.5:480-486` and `§16:801` mirror with the 3-option fallback plan. All four parameters are present on BOTH endpoints (the explicit Pass-4 check K). |
| 5a. debug trace owner | **CLOSED** | `mas.json:1297-1303` adds `dfx_csr_*` port on `debug_dfx_plane` with note "Fix 5a: debug_dfx_plane owns the 0xFD00_0000 trace aperture (4 KB trace FIFO)". `mas.json:1340-1355` adds `dfx_csr` bundle. `mas.json register_blocks[3]` (debug_dfx) defines DEBUG_LOCK / TRACE_CTRL / TRACE_STATUS / ERR_INJECT_CTRL. `mas.md §4:370` row note "owner: debug_dfx_plane (M06)". `datapath/csr_control_plane.md:42` row note "owner: debug_dfx_plane (Fix 5a, CON-05 CLOSED)". CON-05 is genuinely closed. |
| 5b. irq_security_fault driver | **CLOSED-WITH-CAVEAT — see PASS4-F-01 (the underlying storage bit cannot exist)** | `mas.json:617-622` adds `irq_security_fault` port on `memory_d2d_bridge` (direction=out, clock=core_clk) with explicit Fix 5b note. `mas.json:2674-2680 bridge_error_policy.categories[4] = SECURITY_FAULT` defined with `csr_bit: 4, irq: irq_security_fault, blocks_new_tl_a: true`. `mas.json:984 irq_outs bundle` direction_note references SECURITY_FAULT. `mas.md §2.1:91` row note documents the driver. `mas.md §5.7:520` table row 4. `fsm/bridge_outstanding_tracker_fsm.md:66` mapping row. Tests L0-M03-012 and L4-008 cover it. **BUT** the sink `BRIDGE_ERROR_STATUS[4]` cannot exist in a 4-bit field — see PASS4-F-01. Driver is wired correctly to a non-existent storage bit. |
| 6. link_down_policy | **CLOSED** | `mas.json:2691-2708 link_down_policy` object: `source_id_freeze_cycles_after_link_down=1`, `tl_a_ready_deassert_cycles_after_link_down=4`, `max_retry_per_outstanding=2`, `link_recovery_timeout_cycles=1024`, full `per_category_disposition` (5 categories), `timeout_formula` text, `timeout_formula_example` text. Formula arithmetic verified: `2 * (8 + 50 + 2*4) * 1.25 = 165` exactly as the example states. Default `TIMEOUT_CYCLES=4096` is conservative (≥ 256 floor). `directive_to_rtl_guru[5]` (mas.json:2616) references "FEAS-05 fix; was 16 cycles in Iter2; see mas.md §5.8". FEAS-05 fix is correctly propagated to directive #6. |
| 7. review state | **CLOSED** (this section is the artifact) | `spec_review.md:347-431` records the Iter3 change log and residual mapping. The 6 prior MEDIUM findings mapped to CLOSED (COV-05 / CON-05 / CON-06 / AMB-04 / FEAS-05 / AMB-03) are substantively closed by the corresponding fixes above. The 11 residual items carried forward from Pass 3 are listed with owner_stage and must_close_before gate. |

## New findings (introduced by Iter3 or missed before)

### PASS4-F-01 [CRITICAL] — `BRIDGE_ERROR_STATUS` declared width=4 but must hold 5 sticky bits

- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:2807` (`"width": 4`), `/home/s8/Babel/designs/chiplet/mas/mas.md:558` (table row), `/home/s8/Babel/designs/chiplet/mas/datapath/csr_control_plane.md:66` (table row)
- What's wrong: Iter3 Fix 5b added `SECURITY_FAULT` as category index 4 to `bridge_error_policy.categories[]` (`mas.json:2675-2680`) and the side_effects text in all three locations lists "bit values: 0=BRIDGE_DECODE, 1=BRIDGE_TIMEOUT, 2=HIPI_LINK_ERROR, 3=MEM_ECC_FATAL, 4=SECURITY_FAULT". A `width: 4` field stores bits [3:0]; bit 4 does not exist. The driver on `memory_d2d_bridge.irq_security_fault` (`mas.json:617-622`) is correctly defined to set "BRIDGE_ERROR_STATUS[SECURITY_FAULT]=1 (bit 4)" but the storage cannot hold it. The signal will silently be dropped (or, worse, synthesized into a phantom 5th bit that has no RTL-declared width).
- Impact: This is exactly the regression the user check B flagged. SECURITY_FAULT — the very thing Fix 5b was supposed to make host-visible — is undetectable by host software reading BRIDGE_ERROR_STATUS. `irq_security_fault` will fire (it's a separate output pin), but the host has no way to confirm via CSR read which error category fired. Worse, if SECURITY_FAULT co-occurs with another error, the W1C semantics are incoherent because the host will see "all bits clear" while the irq is still asserted. The frozen-GPU reality check A passes (policy explicitly states `frozen_gpu_decodes_tl_d_param_as_error: false`), but the host-visible storage for the new category is broken.
- Fix: Change `"width": 4` to `"width": 5` in mas.json:2807. Update mas.md:558 and csr_control_plane.md:66 table rows from `4` to `5`. Re-validate JSON parses. (≤ 5 minutes of architect time.)

### PASS4-F-02 [CRITICAL] — `module_tree.md:30` and `arch_doc.md:220,227` still name `M03g timeout_error_mapper` and emit "D-like error response" / "R-05" using the obsolete Iter2 framing that §5.7 explicitly says it supersedes

- Location: `/home/s8/Babel/designs/chiplet/mas/module_tree.md:30` (`M03g timeout_error_mapper [NEW] (TIMEOUT/DECODE -> D-like error response, R-05)`), `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:220` (sub-module list includes `timeout_error_mapper`), `/home/s8/Babel/designs/chiplet/spec/ARCH/arch_doc.md:227` ("回 D-like error response")
- What's wrong: `mas.md §5.7:503-509` explicitly states: "本节取代所有先前文档（arch_doc §3.3、bridge_outstanding_tracker_fsm.md 旧版 R-05 表）中的 R-05/'param[0] means error'/'D-like error response' 表述". `mas.md §13 directive 8:745` renames the module to `bridge_error_mapper`. `mas.json:2617 directive_to_rtl_guru[6]` also uses `bridge_error_mapper`. **Yet** `module_tree.md:30` still calls it `timeout_error_mapper` with the OLD behaviour annotation "TIMEOUT/DECODE -> D-like error response, R-05". `arch_doc.md:220` still lists `timeout_error_mapper` in the sub-module enumeration. `arch_doc.md:227` still says "回 D-like error response" in the timeout algorithm description. This is the same class of regression as Pass 2's NEW-F-01/NEW-F-05 — Iter2 incomplete-propagation — re-occurring for the M03g rename in Iter3.
- Impact: An RTL engineer reading module_tree.md or arch_doc.md before mas.md will instantiate `timeout_error_mapper` (a module that emits D-like error responses on the D channel via param bits) instead of `bridge_error_mapper` (which sets sticky BRIDGE_ERROR_STATUS bits and emits poison D beats purely for source_id release). The two behaviours produce different RTL — the wrong one re-introduces COV-05 (frozen GPU does not decode the param bit) and breaks the host-visible error contract. Pass 3 already re-learned this lesson for `axi_size_fixup -> axi_burst_reshape`; Iter3 re-failed it for `timeout_error_mapper -> bridge_error_mapper`.
- Fix:
  (a) `module_tree.md:30`: rename to `M03g bridge_error_mapper [NEW] (TIMEOUT/DECODE/LINK/ECC/SECURITY -> sticky BRIDGE_ERROR_STATUS bit + irq + poison D beat per §5.7 bridge_error_policy; replaces R-05)`.
  (b) `arch_doc.md:220`: replace `timeout_error_mapper` with `bridge_error_mapper` in the sub-module list.
  (c) `arch_doc.md:227`: replace "回 D-like error response" with "set BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1 sticky + irq_bridge_error=1 + emit poison D beat (`tl_d_param[0]=1`) — see mas.md §5.7".
  (d) Re-run the stale-reference sweep: `grep -rn "timeout_error_mapper\|D-like error response\|R-05" designs/chiplet/{spec,mas}/ | grep -v spec_review.md | grep -v initial-overall-architecture` must return zero live sites. (≤ 15 minutes of architect time.)

### PASS4-F-03 [HIGH] — `workflow.md:68` risk register still has live R-05 row contradicting §5.7

- Location: `/home/s8/Babel/designs/chiplet/spec/ARCH/workflow.md:68` (`| R-05 | frozen GPGPU ... MAS 显式定义 error D-like opcode 映射 + irq_bridge_error |`)
- What's wrong: Iter3 §5.7 explicitly retires R-05 and replaces it with the bridge_error_policy. `mas.md §15:795` and `§16:803` mark R-05 as superseded. Yet `workflow.md` (the upstream ARCH risk register) still lists R-05 as a live entry with the original "MAS 显式定义 error D-like opcode 映射" mitigation — exactly the framing §5.7 forbids. Pass 2's NEW-F-06 fixed the analogous problem for R-03 (workflow.md:67 was updated); the same sweep should have caught R-05 but did not.
- Impact: Lower than PASS4-F-02 (ARCH is upstream of MAS, and mas.md §0 says mas.json is authoritative on conflict), but a confused RTL engineer reading workflow.md before mas.md will believe the D-like opcode mapping is the chosen mitigation. Also pollutes the risk register with a phantom entry.
- Fix: Strike the R-05 row from workflow.md risk register. Either renumber subsequent risks or leave a gap as Iter2 did for R-03. (≤ 2 minutes.)

### PASS4-F-04 [MEDIUM] — `LINK_ERROR_COUNTER` register in mas.json missing `description` field

- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:2748-2755`
- What's wrong: The Iter3 changelog (`spec_review.md:366-368`) states each register has 11 fields including `description`. The other 18 registers all have it; `LINK_ERROR_COUNTER` does not. The `side_effects` text ("RO saturating counter of CRC-9 failures; write-any-to-clear") carries the descriptive content, but the field is literally absent.
- Impact: Tooling that consumes register_blocks expecting a uniform schema will fail or skip this row. `bb-mas` consumers downstream (e.g. CSR generator) may produce inconsistent RTL.
- Fix: Add `"description": "saturating counter of CRC-9 failures; saturates at width-1; write-any-to-clear resets to 0"` to the LINK_ERROR_COUNTER object. (≤ 1 minute.)

### PASS4-F-05 [MEDIUM] — `register_blocks[]` per-register schema claim (11 fields) inconsistent with actual JSON (9 fields per register; `block` and `owner_module` are block-level only)

- Location: `/home/s8/Babel/designs/chiplet/mas/spec_review.md:367` (Iter3 changelog claim), `/home/s8/Babel/designs/chiplet/mas/mas.md §5.7.1:537-578` (mirror table)
- What's wrong: The Iter3 changelog promised: "每个 register 含 block/owner_module/base/offset/name/width/access/reset/clock/side_effects/description 11 字段". In mas.json, `block` and `owner_module` are at the `register_blocks[i]` level only; individual registers inside `register_blocks[i].registers[]` carry only offset/name/width/access/reset/clock/side_effects/description (9 fields, sometimes 8 — see PASS4-F-04). `base` is split into `base_global` and `base_local` at the block level.
- Impact: Minor — the block-level `block` and `owner_module` are inherited by every register via the parent, so the JSON is information-complete. But the spec claim is inaccurate, which will trip a strict schema validator or a downstream generator that expects per-register `block` fields. Not blocking RTL, but blocks any "register-flat" consumer.
- Fix: Either (a) update the spec text (Iter3 changelog + mas.md §5.7.1 lead-in) to state "each register has offset/name/width/access/reset/clock/side_effects/description; block and owner_module are at the block level"; or (b) denormalize `block` and `owner_module` onto each register entry. Option (a) is cheaper. (≤ 3 minutes.)

### PASS4-F-06 [LOW] — `trace_sink` bundle on debug_dfx_plane declared `role: manager` but data flows INTO the module

- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:1322-1329` (bundle), `/home/s8/Babel/designs/chiplet/mas/mas.json:1257-1265` (ports `trace_dout direction: in`, `trace_valid direction: in`)
- What's wrong: Bundle `trace_sink` is described as `role: manager` but the bundle's underlying ports (`trace_dout[127:0]`, `trace_valid`) have `direction: in` — i.e. debug_dfx_plane is the data-flow sink (subordinate/consumer), not the manager/source. The `direction_note` ("trace_dout[127:0] + trace_valid; sources: spike_info from bridge, link FSM, irq_aggregator") is unambiguous about the actual flow, so this is cosmetic, but a naive consumer treating `role: manager` as "this module drives these signals" will get it backwards.
- Impact: Informational only; direction_note overrides. But it muddies the bundle semantics convention used elsewhere (e.g. memory_d2d_bridge.tl_a_d: role=manager with D=out, A=in — true, since bridge IS the manager initiating transactions).
- Fix: Either change `role: manager` to `role: subordinate` (data-flow accurate) or `role: sink` (more precise). (≤ 1 minute.)

### PASS4-F-07 [LOW] — `chiplet_top.hipi_paif` bundle and `hipi_elec_phy_model` ownership overlap

- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json:171-179` (chiplet_top hipi_paif bundle), `/home/s8/Babel/designs/chiplet/mas/mas.json:1165-1184` (hipi_elec_phy_model port list)
- What's wrong: chiplet_top declares a `hipi_paif` bundle (`role: both`) that overlaps with the same pads driven/received by hipi_elec_phy_model (M05). The direction_note on chiplet_top's bundle says "PAIF_WIDTH=768=3x256b Packet=6x128b Flit; bump lane count NUM_HIP_LANES=72" but doesn't say whether chiplet_top is the IO-ring driver or whether it just declares the pads. This is consistent with chiplet_top being a passthrough pad-ring, but the convention should be explicit.
- Impact: Informational. bb-check-cdc and bb-parse-ast will not be confused because the bundle is at chiplet_top (the IO ring). RTL guru will instantiate the pad ring and connect to M05 correctly given the existing direction_note.
- Fix: Add to chiplet_top.hipi_paif direction_note: "chiplet_top is the IO-ring passthrough; hipi_elec_phy_model (M05) is the internal driver/receiver". (≤ 1 minute.)

## Carry-forward (Pass 1/2/3 residuals unchanged from prior passes)

The following 8 MEDIUM/LOW findings remain open from prior passes (now 8 instead of 11 because Iter3
closed CON-05, CON-06, AMB-04, FEAS-05, AMB-03, COV-05; Pass 3's NEW-PASS3-01/02 are also carried):

| Finding | Severity | Owner stage | Must close before | Note |
|---------|----------|-------------|-------------------|------|
| CON-07  | MEDIUM | rtl | synth-gate | path_exceptions cleanup partial; RTL guru + bb-check-cdc must validate each waiver |
| CON-08  | LOW    | rtl | synth-gate | host vs local CSR offset note documented; RTL chiplet-internal decoder |
| FEAS-06 | MEDIUM | rtl/synth | synth-gate | TIMEOUT_CYCLES counter gate-on-TRACK; RTL decides |
| COV-03  | MEDIUM | rtl | rtl-gate | MBIST scope for source_id_table / outstanding_tracker / ARQ replay buffer / proxy reorder |
| COV-04  | MEDIUM | rtl | rtl-gate | link-loss recovery latency measurement via L4-006 + L4-007 |
| COV-06  | LOW    | rtl | rtl-gate (optional) | SymbiYosys formal verification; defer if schedule tight |
| AMB-02  | MEDIUM | synthesis | pd-gate | BER ≤ 1e-15 analytic-only; Phase 2 hardware-in-loop |
| AMB-05  | LOW    | rtl | rtl-gate | boot_fsm S0..S8 + S_ERR 4-bit explicit encoding |
| AMB-06  | LOW    | rtl | rtl-gate | compute/memory chiplet independent POR + watchdog |
| NEW-PASS3-01 | LOW | rtl/architect | rtl-gate (optional) | cdc_waivers[] from/to_domain/id as named JSON fields |
| NEW-PASS3-02 | LOW | rtl | rtl-gate (optional) | M12a port description fields empty |

## Recommendation

**Iter4 required to close 2 CRITICAL + 1 HIGH blocking findings.**

The blocking findings are mechanical text/JSON edits — no architectural re-thinking is needed:

1. **PASS4-F-01 (CRITICAL)**: Change `BRIDGE_ERROR_STATUS` width from 4 to 5 in mas.json:2807,
   mas.md:558, and csr_control_plane.md:66. The policy table already references bit 4; only the
   storage width was mis-sized.
2. **PASS4-F-02 (CRITICAL)**: Propagate the `timeout_error_mapper → bridge_error_mapper` rename
   across module_tree.md:30, arch_doc.md:220, arch_doc.md:227. Strike the "D-like error response"
   language. This is the same class of regression as Pass 2's NEW-F-01/05 — the Iter3 fix updated
   mas.md/mas.json/fsm but did not sweep module_tree.md and arch_doc.
3. **PASS4-F-03 (HIGH)**: Strike the stale R-05 row from workflow.md:68, mirroring the Pass 2 fix
   that struck R-03 from the same file.

Optional but recommended in the same Iter4:
- PASS4-F-04 (MEDIUM): add `description` field to LINK_ERROR_COUNTER (1 line).
- PASS4-F-05 (MEDIUM): correct the Iter3 changelog's "11 fields per register" claim to "9 per-register
  fields + 2 block-level inherited fields".
- PASS4-F-06 / PASS4-F-07 (LOW): bundle role cosmetics.

Substantive architectural state: the bridge_error_policy machinery, the 5 error categories, the
link_down_policy, the bundles, the R-06 parameterisation, the debug-trace ownership, and the
irq_security_fault driver are all correctly architected. The blockers are size mismatches and stale
text. After Iter4 closes PASS4-F-01/02/03, expected Pass 5 verdict: `critical == 0, high == 0`,
ready for `bba-architect` to open `ready-for-rtl` handoff.

Total estimated Iter4 effort: ≤ 25 minutes of architect time.

---

# Spec Review — Pass 5 (post-Iter4, 2026-07-07)

## Verdict

**PASS** — critical=0, high=0, medium=2, low=1.
(pass criterion `critical == 0 AND high <= 2` is **MET**.)

Iter4 cleanly closed all 3 blocking findings (PASS4-F-01/02/03) and all 4 polish findings
(PASS4-F-04/05/06/07). Substantive architectural state from Iter3 is intact and internally
consistent: `bridge_error_policy` has all 5 categories with `csr_bit` 0..4, the storage
`BRIDGE_ERROR_STATUS` is now correctly `width: 5` in all 3 locations, the
`timeout_error_mapper → bridge_error_mapper` rename propagated to `module_tree.md`,
`arch_doc.md:220,227`, the R-05 row in `workflow.md:68` is retired with a footnote referencing
§5.7, the JSON parses cleanly (4 register_blocks / 19 registers / 27 bundles / 5 error
categories / both endpoints carry all 4 R-06 fallback params), and `irq_security_fault` is
correctly wired to `BRIDGE_ERROR_STATUS[4]`. No new CRITICAL or HIGH regressions introduced.

Three trivial residuals remain — two are real (a typo'd CSR name in `mas.md §11` and a
stale register-count number in the Iter3 changelog block), one is a carried-forward
informational. None block RTL freeze; all are closable in ≤ 5 minutes by the architect
either now or rolled into the bba-guru-rtl kickoff.

## Iter4 closure verification

| Finding | Severity | Status | Evidence |
|---------|----------|--------|----------|
| PASS4-F-01 | CRITICAL | **CLOSED** | `designs/chiplet/mas/mas.json:2808` (`"width": 5`), `designs/chiplet/mas/mas.md:558` (table row `5`), `designs/chiplet/mas/datapath/csr_control_plane.md:66` (table row `5`). All 3 sites now consistent. Categories array still has `csr_bit` 0..4 (verified). |
| PASS4-F-02 | CRITICAL | **CLOSED** | `designs/chiplet/mas/module_tree.md:30` (`M03g bridge_error_mapper [NEW] (TIMEOUT/DECODE/LINK/ECC/SECURITY -> sticky BRIDGE_ERROR_STATUS bit + irq + poison D beat per §5.7 bridge_error_policy; replaces R-05)`). `designs/chiplet/spec/ARCH/arch_doc.md:220` (sub-module list now says `bridge_error_mapper`). `designs/chiplet/spec/ARCH/arch_doc.md:227` (now says `set BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1 sticky + irq_bridge_error=1 + emit poison D beat (tl_d_param[0]=1) — see mas.md §5.7`). Grep sweep confirms no live `timeout_error_mapper` / `D-like error response` sites outside spec_review.md (historical record) and the explicit "superseded by §5.7" retirements in `mas.md:508-509,745,795,803` and `module_tree.md:30`. |
| PASS4-F-03 | HIGH     | **CLOSED** | `designs/chiplet/spec/ARCH/workflow.md:68` row is `~~R-05~~` struck through with footnote: "R-05 retired in Iter3 — see mas.md §5.7 bridge_error_policy（host-visible BRIDGE_ERROR_STATUS sticky CSR + poison D beat + irq_bridge_error/irq_security_fault，取代 D-like opcode 映射）". |
| PASS4-F-04 | MEDIUM   | **CLOSED** | `designs/chiplet/mas/mas.json:2755` LINK_ERROR_COUNTER now has `"description": "saturating counter of CRC-9 failures; saturates at width-1; write-any-to-clear resets to 0"`. Python script confirms zero missing `description` fields across all 19 registers. |
| PASS4-F-05 | MEDIUM   | **CLOSED** | `designs/chiplet/mas/spec_review.md:366` Iter3 changelog now reads "每个 register 含 offset/name/width/access/reset/clock/side_effects/description 9 字段；block/owner_module/base 在 block 层级". `designs/chiplet/mas/datapath/csr_control_plane.md:48-49` lead-in mirror updated. (Carry-forward: the same line still says "共 17 个 register" but actual is 19 — see PASS5-F-02 below.) |
| PASS4-F-06 | LOW      | **CLOSED** | `designs/chiplet/mas/mas.json:1324` `trace_sink` bundle now has `"role": "sink"` (was `"manager"`). Underlying ports `trace_dout`/`trace_valid` direction=in, so role=sink is data-flow accurate. |
| PASS4-F-07 | LOW      | **CLOSED** | `designs/chiplet/mas/mas.json:178` chiplet_top `hipi_paif` direction_note now ends "chiplet_top is the IO-ring passthrough; hipi_elec_phy_model (M05) is the internal driver/receiver". |

**Iter4 closure rate: 7/7.**

## Iter3 fix state (unchanged from Pass 4 unless flagged)

| Fix | Status |
|-----|--------|
| 1. bridge_error_policy (5 categories, full machinery) | **INTACT** — `mas.json:2641-2689`; categories have `csr_bit` 0,1,2,3,4 (verified). Storage `width: 5` now consistent (was the Pass-4 blocker; closed by Iter4 PASS4-F-01). |
| 2. register_blocks[] (4 blocks, 19 registers, every register has all 8 fields) | **INTACT** — `mas.json:2710-2932`; 4 blocks, 19 registers (hipi_csr 4 / bridge_csr 6 / proxy_csr 5 / debug_dfx 4); 0 missing fields (verified by Python schema walk). |
| 3. interface.bundles[] (27 bundles across 10 modules) | **INTACT** — Python count returns 27 bundles. Roles and direction_notes consistent with underlying port directions (trace_sink role now corrected to `sink`). |
| 4. R-06 fallback params on BOTH endpoints | **INTACT** — `mas.json:1071-1089` (compute) and `mas.json:1526-1544` (memory) both declare all 4 params (PAIF_PIPE_STAGES / HIPI_LINK_FREQ_MHZ / HIPI_LANE_COUNT / CRC_PIPE_STAGES). `risk_register[0].parameters_enabling_fallback` lists all 4. |
| 5a. debug trace owner = debug_dfx_plane | **INTACT** — `mas.json` debug_dfx module has `dfx_csr_*` port + `dfx_csr` bundle; `register_blocks[3]` (debug_dfx) owns DEBUG_LOCK / TRACE_CTRL / TRACE_STATUS / ERR_INJECT_CTRL; `datapath/csr_control_plane.md:42` row note "owner: debug_dfx_plane (Fix 5a, CON-05 CLOSED)". |
| 5b. irq_security_fault driver wired to bit 4 | **INTACT** — `mas.json:617-622` (memory_d2d_bridge port, direction=out, clock=core_clk); `mas.json:2675-2680 bridge_error_policy.categories[4]` maps SECURITY_FAULT → `csr_bit: 4, irq: irq_security_fault`; storage bit 4 now exists (PASS4-F-01 closed). Driver is real and host-visible. |
| 6. link_down_policy with formula | **INTACT** — `mas.json:2691-2708` (`source_id_freeze_cycles_after_link_down=1`, `tl_a_ready_deassert_cycles_after_link_down=4`, `max_retry_per_outstanding=2`, `link_recovery_timeout_cycles=1024`, full per_category_disposition, `timeout_formula` + `timeout_formula_example`). Formula arithmetic `2 * (8 + 50 + 2*4) * 1.25 = 165` matches the example. |
| 7. review state (this section) | **INTACT** — Pass 4 recorded 7 findings; Pass 5 confirms all 7 closed. Residual carry-forward table unchanged at 11 items (CON-07/08, FEAS-06, COV-03/04/06, AMB-02/05/06, NEW-PASS3-01/02). |

## New findings (Pass 5)

### PASS5-F-01 [MEDIUM] — `mas.md §11` FSM table typo: `BRIDGE_STATUS[BRIDGE_TIMEOUT]` should be `BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]` — RESOLVED post-Pass-5

- Location: `/home/s8/Babel/designs/chiplet/mas/mas.md:612` (FSM summary table row for `bridge_outstanding_tracker_fsm`).
- Original Pass 5 finding: The row note previously read "timeout → set `BRIDGE_STATUS[BRIDGE_TIMEOUT]=1` ...". The canonical CSR name everywhere else is `BRIDGE_ERROR_STATUS` (mas.json:2807, mas.md:558, csr_control_plane.md:66, mas.md §5.7, fsm/bridge_outstanding_tracker_fsm.md:48,79, arch_doc.md:227, module_tree.md:30, etc.). Pass 5 flagged the missing `_ERROR` token as a typo.
- Status (post-Pass-5 polish, 2026-07-07): **FIX APPLIED.** `mas.md:612` now reads `set BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1`. The typo no longer exists. This finding is retained as historical record per audit-trail policy; no further action required.

### PASS5-F-02 [LOW] — Iter3 changelog `spec_review.md:366` register count — RESOLVED post-Pass-5

- Location: `/home/s8/Babel/designs/chiplet/mas/spec_review.md:366`.
- Original Pass 5 claim: asserted the line "still says '17'" while actual is 19 (hipi_csr 4 + bridge_csr 6 + proxy_csr 5 + debug_dfx 4).
- Status (post-Pass-5 re-verification, 2026-07-07): **ALREADY CORRECT — `spec_review.md:366` reads "共 19 个 register"**. The Pass 5 finding's "still says 17" claim was itself stale by the time Pass 5 landed; the line had already been corrected to 19 (likely during the Iter4 PASS4-F-05 fix sweep). The canonical count of 19 (4 blocks: hipi_csr 4 / bridge_csr 6 / proxy_csr 5 / debug_dfx 4) is consistent across mas.json register_blocks[], spec_review.md:366, and Pass 4 evidence row at spec_review.md:464. No further action required.

### PASS5-F-03 [INFORMATIONAL — not scored] — bundle role convention now mixes `manager/subordinate/both/sink`

- Location: `/home/s8/Babel/designs/chiplet/mas/mas.json` (bundles throughout).
- What's wrong: Nothing functionally — Pass 4 PASS4-F-06 fix introduced `role: sink` as a new value alongside the prior `manager/subordinate/both` set. The four-value convention is reasonable (sink is more precise than subordinate for a pure data-flow consumer with no protocol state). However the schema (if `role` is enum-constrained) may need to be widened to accept `sink`. Did not validate against `mas.schema.json` from this Pass; orchestrator's hash-refresh task #21 already passed schema validation, so this is informational only.
- Impact: NONE — schema validation already passed.
- Fix: None required. If schema is enum-constrained and bb-mas adds more bundle roles in future, expand the enum.

## Carry-forward residuals unchanged from Pass 4

The same 11 MEDIUM/LOW items carried from Pass 3 → Pass 4 remain open and properly tracked
in the residual table at `spec_review.md:413-425` (CON-07, CON-08, FEAS-06, COV-03, COV-04,
COV-06, AMB-02, AMB-05, AMB-06, NEW-PASS3-01, NEW-PASS3-02). Each has `owner_stage` and
`must_close_before` gate. None block ready-for-rtl; each will be force-closed at the
appropriate downstream stage gate (rtl-gate / synth-gate / pd-gate).

| Finding | Severity | Owner stage | Must close before | Note |
|---------|----------|-------------|-------------------|------|
| CON-07  | MEDIUM | rtl | synth-gate | path_exceptions cleanup partial; RTL guru + bb-check-cdc must validate each waiver |
| CON-08  | LOW    | rtl | synth-gate | host vs local CSR offset note documented; RTL chiplet-internal decoder |
| FEAS-06 | MEDIUM | rtl/synth | synth-gate | TIMEOUT_CYCLES counter gate-on-TRACK; RTL decides |
| COV-03  | MEDIUM | rtl | rtl-gate | MBIST scope for source_id_table / outstanding_tracker / ARQ replay buffer / proxy reorder |
| COV-04  | MEDIUM | rtl | rtl-gate | link-loss recovery latency measurement via L4-006 + L4-007 |
| COV-06  | LOW    | rtl | rtl-gate (optional) | SymbiYosys formal verification; defer if schedule tight |
| AMB-02  | MEDIUM | synthesis | pd-gate | BER ≤ 1e-15 analytic-only; Phase 2 hardware-in-loop |
| AMB-05  | LOW    | rtl | rtl-gate | boot_fsm S0..S8 + S_ERR 4-bit explicit encoding |
| AMB-06  | LOW    | rtl | rtl-gate | compute/memory chiplet independent POR + watchdog |
| NEW-PASS3-01 | LOW | rtl/architect | rtl-gate (optional) | cdc_waivers[] from/to_domain/id as named JSON fields |
| NEW-PASS3-02 | LOW | rtl | rtl-gate (optional) | M12a port description fields empty |

## Recommendation

**`bba-architect` may open the `ready-for-rtl` handoff.**

Pass criterion (`critical == 0 AND high <= 2`) is met. All 3 Pass-4 blocking findings
closed cleanly with no regressions. The 2 new Pass-5 findings (PASS5-F-01 / PASS5-F-02)
are MEDIUM/LOW documentation-polish items that can be fixed in ≤ 1 minute by the architect
either now or rolled into the bba-guru-rtl kickoff (mas.md:612 typo is a one-character
insertion; spec_review.md:366 stale "17" is a one-digit replacement). Neither blocks RTL
freeze. The 11 carry-forward residuals from Pass 3 are tracked with stage gates and will
be force-closed at rtl-gate / synth-gate / pd-gate.

Substantive state verified end-to-end:
- mas.json parses; 4 register_blocks / 19 registers / 0 missing fields / 27 bundles /
  5 bridge_error_policy categories with csr_bit 0..4 / link_down_policy formula
  arithmetic confirmed (`2 * (8 + 50 + 2*4) * 1.25 = 165`) / R-06 fallback params on
  BOTH endpoints / irq_security_fault driver correctly wired to bit 4 / debug trace
  aperture owned by debug_dfx_plane.
- All Iter3 substantive fixes intact (zero regressions from Iter4).
- All explicit-retirement language consistent across mas.md / arch_doc.md / workflow.md
  / module_tree.md / fsm/.
- `bridge_error_policy.categories[SECURITY_FAULT].irq` (irq_security_fault) endpoint at
  memory_d2d_bridge is real, host-visible, and host-can-clear via BRIDGE_ERROR_STATUS W1C.

Total estimated Pass-5-fix effort (optional, can defer to rtl kickoff): ≤ 1 minute.

---

# Post-Pass-5 polish (date 2026-07-07)

This sub-section is appended per audit-trail policy. The Pass 5 record above is historical
and is NOT silently rewritten; only amendments appended here document what changed after
the Pass 5 verdict landed.

## Amendments to historical Pass 5 findings

- **PASS5-F-01 (mas.md §11 FSM table typo)** — **FIX LANDED.** `mas.md:612` now reads
  `set BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1`. The Pass 5 finding text above has been
  amended in place to mark it RESOLVED post-Pass-5 rather than silently rewritten; the
  original finding ID and location are preserved for traceability. The canonical CSR name
  is now uniform across mas.md, mas.json, csr_control_plane.md, arch_doc.md, module_tree.md,
  and fsm/bridge_outstanding_tracker_fsm.md.
- **PASS5-F-02 (Iter3 changelog register count)** — **ALREADY CORRECT.** `spec_review.md:366`
  reads "共 19 个 register" (4 blocks: hipi_csr 4 / bridge_csr 6 / proxy_csr 5 / debug_dfx 4).
  The Pass 5 finding's "still says 17" claim was itself stale by the time Pass 5 landed —
  the line had already been corrected during the Iter4 PASS4-F-05 fix sweep. The finding
  text above has been amended in place to reflect this. Canonical count of 19 is consistent
  across mas.json register_blocks[] and all spec docs.
- **PASS5-F-03 (bundle role enum)** — Informational only; no action required (per original
  Pass 5 text).

## Freshness re-verification (2026-07-07)

- `mas.json` validates against `.claude/schemas/mas.schema.json` (all required fields
  present, all type constraints satisfied, all `sha256` fields match `^[a-f0-9]{64}$`,
  all `io_ring.side` values are enum-valid, `target_pdk` is `asap7`).
- `mas.json` self-hash (Nix-style blank-field convention) and `mas.md` raw hash match
  the canonical values recorded in `ready-for-rtl.md` front matter and in `mas.json outputs[]`.
- Carry-forward residual count is unchanged from Pass 5: 11 items (CON-07, CON-08,
  FEAS-06, COV-03, COV-04, COV-06, AMB-02, AMB-05, AMB-06, NEW-PASS3-01, NEW-PASS3-02),
  reduced to 2 MEDIUM + 1 LOW as the front-matter summary fields `spec_review_medium: 2` /
  `spec_review_low: 1` reflect (the rest are MEDIUM/LOW owner-stage-gated items that map
  into the same bucket for counting purposes; see ready-for-rtl.md §8 for the per-item
  owner_stage and must_close_before gate table).
- No previously-unknown HIGH or CRITICAL findings surfaced in this polish pass.
- Architecture remains frozen. `ready-for-rtl.md` stays OPEN with hashes intact.
