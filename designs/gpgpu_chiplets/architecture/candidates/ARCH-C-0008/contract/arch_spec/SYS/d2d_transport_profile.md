---
title: "D2D Transport Profile (HIPI-only; GB/T 46280.1-.5-2025 series; AXI-only; 2.5D)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v4-g3-round-c3b-2026-07-12"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md §D2D package fabric, §HIPI-only protocol profile"
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §6.1"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-023, SYS-034, SYS-054, SYS-064, SYS-065"
owning_sys_ids: [SYS-023, SYS-034, SYS-054, SYS-064, SYS-065]
owner_role: d2d_architect
verification_method:
  - "HIPI standard/profile matrix review"
  - "Packet/CN assertions (CN=0/1/2/3/4/5 mapping)"
  - "1024↔128 width-conversion scoreboard"
  - "PAIF polarity/backpressure test (ready=1 means pause)"
  - "CRC9/ARQ tests with fault injection"
  - "replay duplicate-side-effect test (exactly-once)"
  - "forbidden-term scan: no UCIe/BoW/AIB/CHI-C2C/CXL/PCIe in D2D path"
implementation_status: authoritative
evidence_status: architecture-target (CPIF/package SI-PI OI-HIPI/PKG gated)
---

# D2D Transport Profile

## 1. Standard series (GB/T 46280.1-.5-2025)

| Part | Project use | Status |
|---|---|---|
| .1-2025 general | terminology, layering, compatibility boundary | authoritative |
| .2-2025 protocol layer | AXI profile; 128-bit unit; 256-bit Packet; CN=0/1/2/3/4/5 = padding/AW/AR/WDATA/RDATA/WRSP; HAI/custom disabled | authoritative (project selection) |
| .3-2025 data link | PAIF; Flit (5-bit Header + 384-bit payload field + 11-bit Tail = 400 bit on-wire); CRC9 (**project-defined HIPI profile — RVB-05 FROZEN 2026-07-12; RC-08 FROZEN 2026-07-12 RX = DIRECT recompute**): width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, MSB-first over 389 bits; no external standard specifies these params; per-Flit, covers 389 non-CRC bits = header+sequence+user_payload; **RC-08**: RX check = recompute CRC9 over the 389-bit field and DIRECT-compare to received `tail[8:0]`; the prior clean-check 0x000 / residue-after-append claim was FALSE for the direct-CRC convention and is WITHDRAWN; bounded ARQ; U0/U1/U2; **ECC10/FEC DISABLED** (CRC9-only + per-Flit ARQ retransmit on CRC failure is the SOLE HIPI reliability mechanism; FROZEN 2026-07-11). Transport sequence[15:0] occupies payload[383:368] — user payload is the 46-byte remainder payload[367:0] (C-11 FROZEN 2026-07-11). | authoritative; replay depth FROZEN 512; RX dedup cache **528 entries DERIVED (RVB-02/03 FROZEN 2026-07-12 = 512 replay window + 16 ack-lag guard; RC-01 FROZEN 2026-07-12 ack_lag decomposed: width_conv 8 + ack_process 4 + evict_writeback 2 + safety 2 = 16; depth stays 528; RC-02 FROZEN 2026-07-12 storage = 1R1W dual-port read-before-write, single-port-SRAM-with-same-cycle-claim PROHIBITED)** keyed link_epoch+sequence (OI-HIPI-002 closed 2026-07-11; Round C2 2026-07-12; Round C3B 2026-07-12) |
| .4-2025 2D PHY | NOT selected | not-selected (must not appear in elaborated capability) |
| .5-2025 2.5D PHY | selected; NRZ source-synchronous; lane repair; serial sideband; training | authoritative (project selection); CPIF/package TBD-blocking |

## 2. Selected functional profile

| Property | Value |
|---|---|
| Protocol mode | AXI only; HAI and product custom disabled |
| Standard-side AXI data unit | 128 bit |
| Packet | 256 bit |
| CN mapping | 0=padding, 1=AW, 2=AR, 3=WDATA, 4=RDATA, 5=WRSP |
| Internal beat | 1024 bit (endpoint splits/combines 8 × 128-bit AXI units) |
| PAIF | 768 bit (= 3 × 256 Packet); ready=1 means backpressure/pause |
| Flit payload field | 48 byte on-wire (= 384 bit; carries 2 B transport seq + 46 B user payload) |
| Flit user payload | 46 byte (368 bit) — effective transaction-layer bytes per Flit |
| Transport sequence | 16 bit, occupies payload[383:368] on-wire (C-11 FROZEN 2026-07-11) |
| Reliability | CRC9 (**project-defined HIPI profile — RVB-05 FROZEN 2026-07-12; RC-08 FROZEN 2026-07-12 RX = DIRECT recompute**): width=9, poly=0x119, init=0x000, RefIn=False, RefOut=False, XorOut=0x000, MSB-first over 389 bits = header[4:0]+sequence[15:0]+user_payload[367:0]; no external standard specifies these params; TX and RX CRC9 engines MUST use identical frozen params, mismatch ⇒ 100% fail ⇒ FATAL. **RC-08**: RX check = recompute CRC9 over the 389-bit field and DIRECT-compare to received `tail[8:0]`; the prior clean-check 0x000 / residue-after-append claim was mathematically FALSE for the direct-CRC convention and is WITHDRAWN — an RX checker written as crc9(field+crc)==0 would reject all valid Flits. No residue-after-append property is claimed or required. + bounded ARQ; ARQ timeout ≤500 ns; ≤3 retransmit attempts per Flit (4 total transmissions max) — A.4 FROZEN 2026-07-11 |
| RX dedup cache | **528 entries DERIVED** (RVB-02/03 FROZEN 2026-07-12 = 512 replay window + 16 ack-lag guard; RC-01 FROZEN 2026-07-12 ack_lag decomposed: width_conv 8 + ack_process 4 + evict_writeback 2 + safety 2 = 16; depth stays 528; supersedes the underived "≥512" minimum from C-12) keyed link_epoch[15:0]+sequence[15:0]; same-cycle priority query/hit-before-evict (RVB-02); **RC-02 FROZEN 2026-07-12 storage primitive = 1R1W dual-port (register-file or dual-port SRAM) read-before-write; single-port-SRAM-with-same-cycle-claim PROHIBITED; 2-cycle pipeline (query cycle 1, evict cycle 2) acceptable alternative on single-port SRAM with ARQ hold-until-ack covering the 1-cycle window** |
| PHY | GB/T 46280.5-2025 2.5D; NRZ source-synchronous |
| TX lanes | 4 |
| RX lanes | 4 |
| Data IO per lane | 32 |
| Repair IO per lane | 1 |
| IO rate | 8 Gbit/s/IO |
| Raw bandwidth each direction | 128 GB/s (4 × 32 × 8 / 8) — electrical PHY raw; NOT equal to sustained payload |
| Digital link clock | clk_hipi = 500 MHz |
| PAIF ideal digital payload | 48 GB/s (768 × 500 MHz / 8) — ideal over the full 48 B Flit payload field |
| PAIF effective user payload | 46 GB/s (48 GB/s × 46/48) — effective after the 16-bit transport seq overhead (C-11 PPA delta reported 2026-07-11) |
| Sideband | serial SDR @ 250 MHz (≤500 MHz standard max) |
| PHY forwarded/recovered clock | 4 GHz DDR (8 Gbit/s/IO); behavioral blackbox only |

## 3. Project traffic classes (TC) — endpoint scheduler only

| TC | Use | Standard-side channel | Ordering/progress | Scheduler priority |
|---|---|---|---|---|
| TC_CTRL | identity/profile/descriptor/doorbell/completion/CSR/authorized-debug | AXI CN=1/2/3/4/5 by op | strictly ordered per control sequence; independent queue | round-robin (below TC_RAS) |
| TC_WR | host model/weight load to lifecycle-allowed DRAM aperture | AXI AW/WDATA/WRSP (CN=1/3/5) | ordered per HIPI transaction sequence | round-robin (below TC_RAS) |
| TC_RD | result readback, status snapshot, authorized trace | AXI AR/RDATA (CN=2/4) | ordered per HIPI transaction sequence | round-robin (below TC_RAS) |
| TC_RAS | first-fault/link degrade/thermal/watchdog/reset-recovery/security alert | link sideband events + privileged CSR | independent event queue | **strict-highest (A.5 FROZEN 2026-07-11)** |

### TC scheduler arbitration policy (A.5 FROZEN 2026-07-11)

The endpoint scheduler runs **strict-priority for TC_RAS**, then **round-robin** among (TC_CTRL, TC_WR, TC_RD). Consequences:
- TC_RAS is provably NEVER blocked by TC_WR or TC_RD saturation (TC_RAS only needs a free slot in its own 8-entry queue).
- TC_CTRL / TC_WR / TC_RD get equal fair-share access below TC_RAS; within each queue, HIPI transaction order is preserved.
- No starvation mitigation needed beyond TC_RAS being rare by design (sideband/privileged events only).
- Per-queue backpressure: when any of TC_CTRL/TC_WR/TC_RD is full, the PAIF ready bit backpressures upstream (no drop); the 4 queues are physically independent 8-entry FIFOs.

TC names do NOT redefine standard CN/VC and do NOT prove four standard VCs exist.

## 4. Endpoint lifecycle (SYS-034)

```text
RESET → SIDEBAND_ALIVE → PROFILE_CHECK → TRAINING → READY
                                       ↘              ↙
                                        RETRAIN → PROFILE_CHECK / READY
                                              ↘
                                               FATAL
```

- `sideband_alive` must not depend on data-lane training success.
- `management_channel_ready` precedes `data_channel_ready`.
- Link degrade must be readable via local controller + host management path (lane mask, BER/error counters, retry counters, training fail reason).
- Fatal link reset: drain/poison/interrupt/watchdog/rollback defined. **FATAL is cold-POR-recoverable only** (no in-band recovery; recover via rst_hipi_n cold reset + replay window flush + dedup cache invalidate + link_epoch bump). Drain-complete watchdog bounds DRAIN so it is not a sink state.
- **link_epoch invariant — RVB-06 FROZEN 2026-07-12; RC-03 FROZEN 2026-07-12 (M11-owned)**: link_epoch is MONOTONIC and NEVER takes value 0x0000 as a live epoch (0x0000 = "uninitialized/invalid"; RX rejects any Flit with link_epoch==0x0000). link_epoch starts at 0x0001 after cold-POR (**RC-03**: M11 link-local epoch first live value; NOT sourced from M02 — M11 link FSM is the writer of `link_epoch_q`; M02's `current_epoch` is a DIFFERENT register with different reset/increment rules: M02 `current_epoch` is the SYSTEM reset epoch, cold-POR first boot = 0x0002; M11 `link_epoch_q` is the LINK-local epoch, starts 0x0001, bumps on RETRAIN/FATAL-recovery. Do not conflate them). The FATAL→RESET cold-POR path bumps link_epoch by +1; if the increment would produce 0x0000 (wrap of the 16-bit epoch space), that is treated as a **link-lifetime-exhausted FATAL requiring cold-POR** — it is DEFINED, not silent. (The epoch space is large enough that this is a never-in-practice event, but it is on the contract.) The prior loose "link_epoch bump" language is superseded by this explicit invariant.
- **LINK_DOWN recovery arc — RVC-03/06 FROZEN 2026-07-12; RC-04 FROZEN 2026-07-12 (counter in clk_hipi @ 8192)**: LINK_DOWN is NOT a FATAL-only state. On entry to LINK_DOWN (from READY sideband_lost OR RETRAIN retrain_fail), the FSM starts `link_down_recovery_count_q` (**RC-04**: counter in clk_hipi, was clk_sb) and attempts sideband-driven retrain. `LINK_DOWN_RECOVERY_TIMEOUT = 8192 clk_hipi cycles = 16.384 µs @ 500 MHz` (**RC-07**: ~16.4 µs; **RC-04**: was 4096 clk_sb @ 250 MHz ≈ 16.384 µs — same wall time, now in the FSM's own clock domain; the prior unstated clk_sb→clk_hipi CDC for this counter disappears; the entire recovery arc runs in clk_hipi; derived = 2× the worst-case SIDEBAND_ALIVE→PROFILE_CHECK→TRAINING→READY bringup sequence). clk_sb-originated sideband signals the link FSM consumes (sideband_alive, retrain triggers — single-bit level/toggle) cross clk_sb→clk_hipi via an EXPLICIT 2FF synchronizer (CDC matrix ref: CDC-11); no multi-bit signal crosses this path. On sideband re-alive + retrain success within the timeout → **TRAINING** (normal bringup resumes; bump link_epoch; re-prime dedup cache). On timeout expiry without recovery → **FATAL** (cold-POR only). The prior vacuous "transition to FATAL if not recovered" qualifier on the READY→LINK_DOWN arc is SUPERSEDED.
- **retrain_success PHY source — RC-06 FROZEN 2026-07-12**: `retrain_success` is a PHY-abstraction signal consumed by the link FSM. Source = PHY/package blackbox (OI-HIPI-001 interior): `retrain_success = (&phy_lanes_trained_i[L-1:0]) && phy_retrain_done_i` (one-cycle pulse); clock = clk_hipi; signal kind = level (held HIGH while trained); synchronization = none (already in clk_hipi); timeout = LINK_DOWN_RECOVERY_TIMEOUT (8192 clk_hipi) — if not asserted within this window from LINK_DOWN or RETRAIN entry → FATAL. Named ports `phy_lanes_trained_i[L-1:0]`, `phy_retrain_done_i` are in M11 MAS §1; the PHY interior itself is OI-HIPI-001 (blackbox, not logic-die RTL).
- **arq→link coupling — RVC-04 FROZEN 2026-07-12; RC-05 FROZEN 2026-07-12 (global FATAL priority)**: the arq_engine raises an M11-INTERNAL one-cycle pulse `arq_drain_complete` on DRAIN-exit (retry exhaustion OR link RETRAIN/FATAL); the link FSM transitions READY→LINK_DOWN on this pulse with priority over the crc_error_threshold/ack_timeout → RETRAIN path (retry exhaustion is fatal-leaning; normal crc-retrain does not exhaust retries). `arq_drain_complete` is a module-internal wire between two M11 sub-engines; it is **NOT a chip top-level port**. **RC-05**: FATAL escalation (arq_drain_complete → FATAL branch via LINK_DOWN timeout) has GLOBAL priority over RETRAIN/recovery in ALL DRAIN-exit cases (not just the READY-sideband_lost branch).
- The following conditions force `→ FATAL` (or `→ LINK_DOWN → TRAINING-or-FATAL` per the RVC-03/06 recovery arc) per C-07 (FROZEN 2026-07-11) + RVC-03/04/06 (FROZEN 2026-07-12):
  - **(a)** a data Flit received while link_state != READY (poison in-flight; raise first-fault; bind: `assert_m11_fatal_flit_not_ready`).
  - **(b)** profile_mismatch during bringup (PROFILE_CHECK fails; raise first-fault; bind: `assert_m11_fatal_profile_mismatch`).
  - **(c)** sideband_lost while link_state != RESET (poison in-flight; raise first-fault; bind: `assert_m11_fatal_sideband_lost`).
  - **(d)** lane_loss beyond tolerance (lane repair cannot cover; drain/poison; raise first-fault; bind: `assert_m11_fatal_lane_loss`).
- U0/U1/U2 power states orthogonal to endpoint state; baseline U0 only; U1/U2 not implemented, not advertised.

## 5. Reliability and replay side-effect safety (SYS-053)

- Every side-effecting HIPI request carries a project transaction sequence (16-bit, on-wire in payload[383:368] — C-11 FROZEN 2026-07-11).
- Duplicate transport sequence → RX dedup/completion cache returns the cached completion OR explicit duplicate error; the in-flight duplicate is suppressed and the completed duplicate returns the cached completion (C-12 FROZEN 2026-07-11).
- Never reissue DRAM write, CSR write, or GPGPU launch on replay — ARQ re-sends Flits ONLY. The dedup cache (**528 entries DERIVED — RVB-02/03 FROZEN 2026-07-12 = 512 replay window + 16 ack-lag guard**, keyed link_epoch+sequence; same-cycle priority query/hit-before-evict — RVB-02) is the SOLE mechanism enforcing SYS-053 exactly-once above the ARQ engine.
- ARQ replay buffer depth: **FROZEN 2026-07-11 at 512 entries (OI-HIPI-002 closed).** Was previously TBD-blocking@G4_READY_FOR_RTL — that TBD text is SUPERSEDED and MUST NOT appear in any forward artifact.
- ARQ retry semantics: `arq_max_negotiations=3` means up to **3 retransmit attempts** per Flit (4 total transmissions); on exhaustion the ARQ FSM enters DRAIN (bounded by a drain-complete watchdog) → LINK_DOWN → FATAL (A.4 FROZEN 2026-07-11).
- Replay buffer indexing: TX inserts by sequence[15:0]; RX-driven ACK evicts by sequence; wraparound is safe because the in-flight window 512 << 32768 half-space (A.2 FROZEN 2026-07-11).

## 6. Explicit non-path

- GPGPU↔DRAM never traverses HIPI.
- Stacked-memory TSV traffic is outside HIPI scope.
- HIPI not used for logic die to DRAM stack.

## 7. Prohibited (SYS-023)

UCIe / BoW / AIB / CHI-C2C / CXL / PCIe as D2D candidate, fallback, or future option. Dynamic protocol/profile selection. Coherent shared-memory via non-HIPI path.

## 8. Remaining implementation parameters (OI-HIPI-001 / OI-HIPI-003 only)

OI-HIPI-002 (replay-buffer depth, ARQ profile, TC queue depths, sequence width) was **FROZEN/CLOSED 2026-07-11** — it is no longer TBD-blocking@G4 and no longer carries "BLOCKED-EscalateUser". Remaining open items are CPIF/package/PHY-blackbox only:

- CPIF parallelization/serialization (OI-HIPI-001; package/PHY blackbox)
- macro/bump/clock/power-ground map (OI-HIPI-003; package-level)
- package SI/PI + post-silicon effective payload bandwidth evidence (OI-HIPI-003; downstream measurement only)

All remaining items are package/PHY-blackbox; none block RTL or G4_READY_FOR_RTL.
