---
title: "M15 dram_stack_blackbox — FSM (model-only)"
module_id: M15
status: complete
model_only: true
revision: "mas-v5-g3-fix-round-c3b-2026-07-12-refresh-phase-a-model-rc10-collision-slVERR-both-dirs-rc13"
---

# M15 dram_stack_blackbox — FSM

## 1. FSMs (model-only)

| FSM | Owner | States | Notes |
|---|---|---|---|
| storage_model FSM | per-bank behavioral model | IDLE/ACTIVATE/READ_WRITE/PRECHARGE/REFRESH/REFRESH_COLLIDE/ILLEGAL | 64 banks independently. **Round C3B (RC-10): the `tRFC=32 cycles` refresh duration modeled by this FSM is a Phase-A abstract busy-model PLACEHOLDER for the behavioral model; it is NOT real JEDEC tRFC. Real DDR4 4H-stack tRFC ≈ 140-175 cycles @ 500 MHz is owned by OI-MEM-006 (product_memory_gate). Do NOT treat the 32-cycle figure as authoritative for analog retention closure — it is a placeholder pending the product-memory-gate analog retention model.** |
| bist_model FSM | per-die | IDLE/RUN/DONE/FAIL | BISR March-C behavioral; explicit FAIL path |
| write_completion_model FSM | per in-flight AW | IDLE/WR_PEND/ECC_CHECK/REFRESH_CHK/DURABLE/FAULT | drives wr_rsp_*; emits SLVERR on illegal/refresh-collision (RC-13: both READ and WRITE refresh-collisions return SLVERR+poison; DECERR is reserved for decode-miss ONLY) |

## 2. storage_model transition table (per bank, with REFRESH_COLLIDE + ILLEGAL arcs)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | ACTIVATE cmd | ACTIVATE | open row; model tRCD |
| IDLE | ILLEGAL cmd (bad opcode / bad layer / bad bank-group) | ILLEGAL | reflect back as DECERR on rresp (read) or wr_rsp_code (write); raise M14 first_fault via wr_rsp_poison/rpoison |
| IDLE | REFRESH cmd | REFRESH | model tRFC (32 cycles) — **Phase-A abstract busy-model placeholder (RC-10); NOT real JEDEC tRFC. Real DDR4 4H-stack tRFC ≈ 140-175 cycles @ 500 MHz is owned by OI-MEM-006 (product_memory_gate); the 32-cycle figure is a behavioral-model stand-in and MUST NOT be treated as authoritative for analog retention closure.** |
| ACTIVATE | tRCD elapsed | READ_WRITE | accept read/write |
| READ_WRITE | READ cmd | READ_WRITE | model tRL; emit rdata + rdata_tag + rresp + ecc_status after tRL |
| READ_WRITE | WRITE cmd | READ_WRITE | model tWL; absorb wdata; schedule write_completion_model FSM |
| READ_WRITE | **REFRESH cmd issued by refresh_scrub engine while bank has an open row** (Round C2 — RVC-10: detection is at CMD ISSUE, not via resp channel; Round C3B — RC-13: response is SLVERR+poison for BOTH directions, NOT write=DECERR/read=SLVERR asymmetry) | REFRESH_COLLIDE | **Three DISJOINT aspects (RVC-10) + RC-13 symmetry fix:** (a) **Detection event** — the collision is flagged the cycle the REFRESH cmd is ISSUED into an active (row-open) bank; the M15 model observes the cmd opcode + bank state at issue and transitions this cycle (NOT via the resp channel — the resp-channel wording is withdrawn, see superseded-record block below). (b) **Wait condition** — the bank holds REFRESH_COLLIDE until tRFC (32 cycles — Phase-A abstract busy-model placeholder per RC-10 note above; real tRFC owned by OI-MEM-006) elapses; during this window, new cmds to this bank are stalled. (c) **Response action — RC-13 symmetry:** for BOTH the colliding WRITE and the colliding READ, the response is **SLVERR (2'b10) + poison** (`wr_rsp_code=SLVERR + wr_rsp_poison=1` for write, `rresp=SLVERR + rpoison=1` for read); M14 first-fault is raised via the respective poison line. **DECERR (2'b11) is RESERVED for decode-miss ONLY (bad opcode / bad layer / bad bank-group) — see IDLE→ILLEGAL row; refresh-collision is NOT a decode-miss and therefore MUST NOT return DECERR. The Round C2 `wr_rsp_code=DECERR + wr_rsp_poison=1` write-side wording is WITHDRAWN (kept as `>`-quoted record below); both directions now return SLVERR+poison symmetrically.** The response is emitted through the normal write_completion_model / read-retire paths (not a separate resp-channel "collision report"). **M14 write_completion FSM §3 row 51 currently says refresh-collision write → DECERR; this is owned by main-agent (C1/C3A territory); the M14 §3 row 51 MUST be synced to SLVERR (not DECERR) by the main agent to match this RC-13 symmetric contract — see coupling note in §5 invariants below.** |
| READ_WRITE | PRECHARGE cmd | PRECHARGE | model tRP |
| PRECHARGE | tRP elapsed | IDLE | row closed |
| REFRESH | tRFC elapsed | IDLE | refresh complete |
| REFRESH_COLLIDE | **tRFC (32 cycles — Phase-A abstract busy-model placeholder per RC-10) elapsed since entry** (Round C2 — RVC-10: wait condition is tRFC elapsed, NOT "collision reported via resp channel") | IDLE | refresh complete; bank re-armed for new cmds; the colliding READ/WRITE response was already emitted through its normal path at entry (per aspect (c) of the READ_WRITE→REFRESH_COLLIDE row above — **RC-13: BOTH directions SLVERR+poison, NOT write=DECERR**) |
| ILLEGAL | resp reflected back | IDLE | return to ready |

> **Superseded wording (RVC-10, withdrawn, kept as a `>`-quoted record per contract):**
> > `| REFRESH_COLLIDE | collision reported via resp channel | REFRESH | continue refresh; once tRFC elapses return to IDLE |`
> This row mixed a wait-condition ("reported via resp channel") with an action ("continue refresh") and left detection ambiguous (suggested the collision is learned via the resp channel rather than at cmd issue). Round C2 restates the REFRESH_COLLIDE arc with three DISJOINT aspects: (a) detection at cmd issue (M15 observes cmd opcode + bank state the cycle the refresh cmd is issued into an open-row bank); (b) wait condition = tRFC (32 cycles) elapsed; (c) response action per read vs write (DECERR+wr_rsp_poison for write; SLVERR+rpoison for read), emitted through the normal retire paths. The "resp channel" detection wording is withdrawn; detection is at cmd issue.

> **Superseded wording (RC-13, withdrawn, kept as a `>`-quoted record per contract):**
> > The Round C2 §2 READ_WRITE→REFRESH_COLLIDE row aspect (c) said: "for the colliding WRITE: `wr_rsp_code=DECERR + wr_rsp_poison=1`; for the colliding READ: `rresp=SLVERR + rpoison=1`" — an asymmetry where write-collision returned DECERR and read-collision returned SLVERR. The §3 write_completion_model `REFRESH_CHK → FAULT` row mirrored this with "`wr_rsp_code ← DECERR`".
>
> Round C3B withdraws this asymmetry: refresh-collision is NOT a decode-miss (the opcode, bank, and layer are all valid; the failure is that a refresh was in progress when the access was issued). DECERR (2'b11) is now RESERVED for decode-miss ONLY (bad opcode / bad layer / bad bank-group). For a refresh-collision, BOTH the colliding READ and the colliding WRITE return SLVERR (2'b10) + poison (`rpoison` for read, `wr_rsp_poison` for write). This restores symmetry between the read and write directions and aligns the AXI resp-code semantics (DECERR = "I cannot decode this transaction"; SLVERR = "I could not complete this (otherwise-decodable) transaction"). The Round C2 wording is kept above as a `>`-quoted record; the live contract is the symmetric SLVERR+poison for both directions.
>
> **Coupling to M14 (RC-13):** M14 write_completion FSM §3 row 51 currently encodes the refresh-collision write-path response as DECERR. That row is owned by main-agent integration (C1/C3A territory — this Domain C scope owns M14 thermal §5 + M15 only, NOT M14 §3). The main agent MUST sync M14 §3 row 51 to SLVERR (not DECERR) so M14 and M15 agree on the symmetric SLVERR+poison refresh-collision contract. Until that sync lands, M15 models SLVERR+poison and M14 §3 row 51 may transiently say DECERR — the main agent owns the cross-module reconciliation.

## 3. write_completion_model transition table (per in-flight AW)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | WRITE absorbed by storage_model | WR_PEND | allocate entry; capture wr_rsp_tag from cmd_tag |
| WR_PEND | row write committed | ECC_CHECK | compute ECC over 8 slices |
| ECC_CHECK | all slices clean or CE | DURABLE | mark durable; wr_rsp_code ← OKAY (CE is corrected in M14) |
| ECC_CHECK | any slice UCE | FAULT | wr_rsp_poison=1; wr_rsp_code ← SLVERR; raise M14 first_fault via ecc_status |
| ECC_CHECK | (checking) | REFRESH_CHK | check refresh-collision state |
| REFRESH_CHK | refresh collision on this bank | FAULT | wr_rsp_poison=1; wr_rsp_code ← **SLVERR (2'b10)** (RC-13: was DECERR in Round C2; now SLVERR to match the read-direction and reserve DECERR for decode-miss ONLY); raise M14 first_fault |
| REFRESH_CHK | no collision | DURABLE | proceed |
| DURABLE | wr_rsp_valid & wr_rsp_ready (M14 accepting) | IDLE | assert wr_rsp_valid with wr_rsp_tag + wr_rsp_code; free entry |
| FAULT | wr_rsp_valid & wr_rsp_ready | IDLE | assert wr_rsp_valid with wr_rsp_tag + wr_rsp_code + wr_rsp_poison; free entry |

## 4. bist_model transition table (per-die, with explicit FAIL)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | mem_init (BISR start) | RUN | run March-C across the die's storage |
| RUN | March-C complete + no unrecoverable rows | DONE | report repair decisions via bist_repair_status |
| RUN | March-C complete + unrecoverable row detected | FAIL | latch fail_code in bist_repair_status; M14 dram_init FSM transitions to BIST_FAIL |
| DONE | (terminal until reset) | DONE | hold repair decisions stable |
| FAIL | (terminal until reset) | FAIL | hold fail_code; only POR clears |

## 5. Invariants
- Behavioral model only — does NOT model analog effects (Vpp droop, refresh retention, etc.).
- ECC status consistent with M14 ECC polynomial (8 slices × 2-bit {clean,CE,UCE,reserved}).
- 4 data dies act in concert (same cmd, same bank, same row) → effective 1024-bit beat.
- **No silent drop**: illegal cmds and refresh-collision writes/reads are reflected back with SLVERR + poison (DECERR reserved for decode-miss ONLY per RC-13); the model never fabricates a clean completion.
- **Write completion is by durability point**: `wr_rsp_valid` asserts only after the row write commits AND ECC AND refresh-collision checks pass (or the FAULT arc reports the failure).
- **RC-10 (Round C3B) — refresh tRFC is a Phase-A abstract busy-model placeholder**: the `tRFC=32 cycles` figure used in the storage_model REFRESH / REFRESH_COLLIDE rows is a behavioral-model stand-in. Real DDR4 4H-stack tRFC ≈ 140-175 cycles @ 500 MHz is owned by OI-MEM-006 (product_memory_gate). Do NOT close analog retention on the 32-cycle figure — the analog model is gated by the product_memory_gate open item and will replace the placeholder when the gate clears.
- **RC-13 (Round C3B) — refresh-collision response is SLVERR+poison in BOTH directions**: a refresh-collision is NOT a decode-miss (the opcode/bank/layer are all valid; the failure is that a refresh was in progress when the access issued). DECERR (2'b11) is reserved for decode-miss ONLY (see IDLE→ILLEGAL row). The Round C2 write=DECERR / read=SLVERR asymmetry is WITHDRAWN. The contract is now symmetric: write-collision → `wr_rsp_code=SLVERR + wr_rsp_poison=1`; read-collision → `rresp=SLVERR + rpoison=1`. **Coupling to M14**: M14 write_completion FSM §3 row 51 currently encodes the refresh-collision write-path response as DECERR. That row is owned by main-agent integration (C1/C3A territory). The main agent MUST sync M14 §3 row 51 to SLVERR (not DECERR) so M14 and M15 agree on the symmetric SLVERR+poison refresh-collision contract. Until that sync lands, M15 models SLVERR+poison and M14 §3 row 51 may transiently say DECERR — the cross-module reconciliation is main-agent-owned (this Domain C scope does NOT touch M14 §3).
