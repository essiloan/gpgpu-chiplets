---
title: "Dual AXI Fabric Contract (1024-bit AXI4 2M×1S data + 32-bit AXI-Lite 1M×2S control)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-round-c1-2026-07-12-opp-bound-fairness-fatal-enum"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §3, §5.1"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §Dual-fabric connectivity 与 forward-progress contract"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-022, SYS-047, SYS-051, SYS-052"
owning_sys_ids: [SYS-022, SYS-047, SYS-051, SYS-052, SYS-055]
owner_role: interconnect_owner
verification_method:
  - "AXI/AXI-Lite protocol assertions on both fabrics"
  - "width/connectivity lint"
  - "dual-master stress: GPGPU + HIPI bulk with random skew/backpressure"
  - "control-progress-under-data-saturation test"
  - "combinational-loop lint on every master/slave/CDC interface"
implementation_status: authoritative
evidence_status: architecture-target
---

# Dual AXI Fabric Contract

Baseline uses two physically separate fabrics. They MUST NOT be merged into a 2M×3S wide crossbar.

## 1. Data fabric (M10 `axi_mem_fabric_2m1s`)

| Property | Value |
|---|---|
| Protocol | AXI4 |
| Topology | 2 masters × 1 slave |
| Data width | 1024 bit |
| Address width | 64 bit |
| Downstream ID width | 8 bit |
| Masters | M0 = `gpgpu_memory_adapter_axi4` (IDs 0x00..0x0F, ≤16 OS); M1 = `hipi_bulk_adapter_axi4` (IDs 0x10..0x17, ≤8 OS) |
| Slave | S0 = `dram_stack_controller` |
| Total outstanding budget | 24 |
| Arbitration | per-request AR/AW at single accept point; **opportunity-bounded forced-grant fairness as an INDUCTIVE SAFETY property (Round C3B 2026-07-12, RA-02 — supersedes the Round-C1 `eventually[0:N]` SVA)**: three windows — both-HIGH (both carry TC_RAS) → same-class RR `SAME_CLASS_MAX=1`; single-HIGH → HIGH-quota `Q_HIGH=4` caps the single HIGH then force-grants the non-HIGH `HIGH_RIVAL_MAX=4`; none-HIGH (both EQUAL) → same-class RR `SAME_CLASS_MAX=1`. Per-requester `lost_opp[N]` counter NEVER exceeds the bound; on reaching it, the next accepted-grant-opportunity MUST accept N. Forced-waiter withdrawal escape (RA-05). Frozen priority (RA-09, high→low): security/fatal → forced-reservation (wins over aw_boost) → W-before-AW `aw_boost_req` → normal quota/RR. Slot-full cycles do NOT count (environment stall). NO `eventually` in any SVA — BMC + k-inductible directly. **bounded-service TARGET; formal proof is the HONEST OBLIGATION `OI-M10-ARB-BSV-01`, NOT yet proven** (MAS §5). |
| Response routing | BID/RID + live transaction context + disjoint ID pools |
| Write-data interleave | FORBIDDEN (AW locks write_owner through WLAST) |
| Fatal-cause reporting | `fabric_fatal_o` (1-bit sticky pulse) + `fabric_fatal_cause_o[2:0]` mutually-exclusive canonical 5-value enum (NONE=000, SECURITY=001, PROTOCOL=010, TIMEOUT=011, RESERVED=100; 3'b101/3'b110/3'b111 reserved-illegal) — NO bit reuse (RVA-11 + G3 Round C1 reconciliation 2026-07-12 Decision 1, MAS §6.1). Cause→enum mapping: stale-epoch / decode-miss / firewall-DENY (DEVERR or SLVERR) / late-real-after-synth / B-without-AW → PROTOCOL; service-timeout / WLAST-stall → TIMEOUT; firewall `2'b11` reserved / strap-invalid / security-class → SECURITY. |
| AW-before-W ordering (L-02) | W admitted only after matching AW owns a scoreboard entry (`w_gate_for_owner[N]`); W-gate is a single registered form (`WREADY_N` is a registered pure function of scoreboard state, RVA-08/09); AW/W independent arrival is NOT an error — it is a **progress path** (W backpressured by registered `WREADY_N=0` + AW-priority-boost via `aw_boost_req[N]`, no timer). **Orphan-W is withdrawn entirely** (Decision 2): NO orphan-W terminal, NO fabricated BID, NO B-without-AW. Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. The pure invariant "never generate a B without an accepted AW context" (`assert_m10_no_b_without_aw_context_14b`) is retained as an invariant, not as a positive orphan-W terminal (MAS §7). |
| DECERR policy | consume required W beats then emit exactly one DECERR |
| Timing | no input-to-output combinational path |

## 2. Control fabric (M07 `axil_ctrl_fabric_1m2s`)

| Property | Value |
|---|---|
| Protocol | AXI4-Lite |
| Topology | 1 master × 2 slaves |
| Data width | 32 bit |
| Address width | 64 bit |
| ID | none (AXI-Lite has no ID) |
| Master | lifecycle-authorized HIPI-or-JTAG via `ctrl_ingress_mux` (M06) |
| Slaves | S0 = `gpgpu_cmd_csr_adapter` (inside M08); S1 = `system_csr` (M05) |
| Outstanding | 1 |
| Posted write | none |
| Independence rule | control/status availability MUST NOT depend on DRAM/data-fabric progress |
| Ingress ownership | exactly one HIPI-or-JTAG owner; switch only at AXI-Lite quiescent point (no outstanding R/W, no half AW/W) |
| JTAG policy | TEST or authorized DEV only; LOCKED exposes safe-status allowlist only |
| Unknown/unaligned address | deterministic DECERR |

## 3. Forward-progress contract (SYS-003, SYS-012, SYS-047)

- Data fabric: each channel (AR, AW) provides **bounded forward progress** when one requester is persistently active. The bound is the Round C3B **inductive-safety** form (MAS M10 §5, RA-02): per-requester `lost_opp[N]` NEVER exceeds `HIGH_RIVAL_MAX=4` (non-HIGH vs single-HIGH) or `SAME_CLASS_MAX=1` (same-class RR — both-HIGH or both-EQUAL); on reaching the bound the next accepted-grant-opportunity MUST accept N (`forced_grant_pending[N]`). An accepted-grant-opportunity requires (i) ≥1 grant-eligible VALID requester, (ii) an allocatable slot this cycle, AND (iii) the registered grant decision commits; slot-full cycles are environment stalls and do NOT count. Mechanisms: HIGH-quota `Q_HIGH=4` (single-HIGH window only) + force-grant, same-class RR (both-HIGH or none-HIGH), slot reservation for the forced winner (refill-race elimination), forced-waiter withdrawal escape (RA-05), frozen priority (RA-09). NO `eventually` in any SVA. **bounded-service TARGET; formal proof is the HONEST OBLIGATION `OI-M10-ARB-BSV-01`, NOT yet proven.** See MAS M10 §5.4 for the inductive argument and §5.3 for the bindable SVA template (`assert_m10_opportunity_bound_safety`, canonical — the Round-C1 duplicate IDs `_6`/`_23` are aliases only) with its environment `assume` blocks (RVA-02). A two-requester executable reference model (main agent) is spec-consistency evidence ONLY — NOT an RTL formal proof.
- **Withdrawn (Round C1 2026-07-12)**: the Round-B wall-clock bound `W_max_awar=7` (unsaturated) and `24583` cycles (saturated) — they were derived under an internally-contradictory construction (RVA-01..05) and are NOT the active arbitration bound. They appear only in the `withdrawn_2026_07_12_round_c1` historical note in MAS M10.
- Write-owner lock cannot be held indefinitely by W stall (WLAST-stall timeout frozen at 256 cycles, MAS M10 §FSM.8); the slot's `terminal_latched` bit freezes both watchdogs on first synth terminal (RVA-10).
- Control fabric: physically separate from data fabric → DRAM saturation, GPGPU saturation cannot block identity/first-fault/reset-cause/link-state/recovery control.
- `TC_CTRL` and `TC_RAS` retain independent queue/reserved progress under `TC_WR`/`TC_RD` saturation.

## 4. Prohibited fabric configurations (SYS-022)

- 1024-bit 2M×3S merged crossbar
- Mesh NoC
- Pluggable multi-compute fabric
- Dynamic QoS / credit shaping / complex traffic-class scheduler (evidence-gated only)
- Data master accessing CSR; control master accessing DRAM (static firewall enforced)

## 5. Static access matrix (SYS-009; from idea/03)

| Initiator | DRAM aperture | GPGPU command CSR | System CSR/debug | Reserved/unknown |
|---|---|---|---|---|
| GPGPU memory adapter | R/W within `gpgpu_mem_window` | deny | deny | deterministic error/poison |
| HIPI bulk adapter | R/W only in lifecycle-allowed host aperture | deny | deny | AXI DECERR + first-fault |
| HIPI control / authorized JTAG mux | deny | R/W by lifecycle policy | R/W by lifecycle/debug policy | AXI-Lite DECERR + audit |
| Local system controller | direct local control signals | direct ownership | direct ownership | not applicable |

All regions non-overlapping; decode priority MUST NOT mask an overlap.

## 6. Evidence status

implementation_status: authoritative (fabric shape frozen). evidence_status: architecture-target (no synthesis/P&R closure yet).
