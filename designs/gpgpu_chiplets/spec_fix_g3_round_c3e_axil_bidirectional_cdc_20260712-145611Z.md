---
title: "GPGPU Chiplets — G3 Directed Fix Round C3E: M13 bidirectional AXI4-Lite CDC bridge"
type: spec-fix
scope: G3_round_c3e_axil_bidirectional_cdc
design: gpgpu_chiplets
created: 2026-07-12T14:56:11Z
closes: [H-A, M-A, M-B, L-A, L-B]        # from the post-C3D independent review
prior_rounds: [C1, C2, C3A, C3B, C3C, C3D]
method: main-agent adjudication + 1 bba-architect (disjoint file ownership) + main-agent independent verification
readonly_boundaries_honored: true
rtl_modified: false
claude_harness_modified: false
idea_modified: false
handoff_touched: false
ready_for_rtl: NOT-OPENED
freshness_gate: PASS            # verify_mas_outputs.py ok=true checked=128 drift=0 missing=0
semantic_contract_gate: PASS    # scripts/semantic_contract_gate.py 7/7 ok
mas_json_self_hash: "288b8ab9763a34662d7a90aab2c5f1851d3e04e3dee2c555f353772d3dcb1158"
verdict: FIXES-APPLIED-STOP-AT-G3-GATE
---

# G3 Directed Fix Round C3E — M13 full bidirectional AXI4-Lite CDC bridge

> Directed fix of the post-C3D review's H-A/M-A/M-B/L-A/L-B ONLY. No re-review, no
> handoff, no RTL/`.claude/**`/`idea/` modification, no synthesis. `ready-for-rtl`
> stays CLOSED; stop at the G3 user gate.

## 0. What was broken (post-C3D review) and the frozen fix

C3D widened the M13 control-path address to a genuine 64-bit AWADDR/ARADDR (closing the
prior H-02), but left M13 a **half-duplex** bridge: a single `cbb_req_ack_sync` carried a
107-bit FORWARD request and returned only a **1-bit ack**. Consequences the post-C3D
review flagged:

- **H-A** (HIGH): control-plane **reads have no RDATA[31:0] return path** — the 1-bit ack
  cannot carry read data back to the requesting HIPI/JTAG master.
- **M-A** (MEDIUM): the 107-bit word packed `{AWADDR64, AWPROT3, WDATA32, WR1, rsv7}` —
  **WSTRB[3:0] was dropped** (replaced by WR+rsv), so byte-lane info was destroyed and
  M05's sub-word-write DECERR rule was unenforceable for HIPI/JTAG masters.
- **M-B** (MEDIUM): the freshness gate (`verify_mas_outputs.py`) is **hash-only** — a
  semantically broken contract (wrong field-sum, missing return path) passes it silently.
- **L-A** (LOW): CDC-04 `area_delta_vs_prior: none` was wrong once a second mailbox exists.
- **L-B** (LOW): a legacy 2-bit `reset_epoch_o` port lingered with no active consumer.

**Frozen fix:** M13 becomes a **full bidirectional** bridge with **two independent**
`cbb_req_ack_sync` mailboxes:

| Mailbox | Direction | DataWidth | Packed fields (MSB→LSB) |
|---|---|---|---|
| request | clk_hipi → clk_sys | **120** | `{epoch[15:0], is_write[0], addr[63:0], prot[2:0], wdata[31:0], wstrb[3:0]}` = 16+1+64+3+32+4 |
| response | clk_sys → clk_hipi | **51** | `{epoch[15:0], is_read[0], resp[1:0], rdata[31:0]}` = 16+1+2+32 |

Strictly single-outstanding; AW/W latched separately (either order) and joined; AR issues a
read independently; exactly one response per accepted request.

## 1. Field-conservation matrix (independent transaction model, `/tmp/rev_c3e_txn.py`)

A fresh behavioral model (not reused from any architect script) packs/unpacks the pinned
120/51 words and drives the bridge. Bit-order verified collision-free by a maximal-word
round-trip (all-ones in every field unpacks exactly).

| AXI element | Direction | Carried in | Width | Conserved? | Evidence |
|---|---|---|---|---|---|
| AWADDR / ARADDR | fwd | request `addr` | 64 | ✓ | maximal round-trip; pa[63:32] reaches M06 guard |
| AWPROT / ARPROT | fwd | request `prot` | 3 | ✓ | round-trip |
| WDATA | fwd | request `wdata` | 32 | ✓ | round-trip |
| **WSTRB** | fwd | request `wstrb` | **4** | **✓ (M-A)** | 4 partial-write patterns; each enabled lane=0xFF, each disabled lane=0x00 |
| write/read select | fwd | request `is_write` | 1 | ✓ | is_write=1 write, =0 read |
| **RDATA** | rev | response `rdata` | **32** | **✓ (H-A)** | read round-trips 0xCAFE_F00D bit-for-bit |
| BRESP / RRESP | rev | response `resp` | 2 | ✓ | OKAY/DECERR propagate on B/R |
| resp is R vs B | rev | response `is_read` | 1 | ✓ | correlation checks direction |
| epoch (both ways) | fwd+rev | `epoch` | 16 | ✓ | stamped on req, echoed on resp; mismatch dropped |

Byte-lane conservation (M-A) and read-data conservation (H-A) both hold bit-for-bit.

## 2. State-model results (`/tmp/rev_c3e_txn.py`, all PASS)

| Scenario | Check | Result |
|---|---|---|
| Field sums / bit-order | 120 & 51 pack/unpack, maximal-word round-trip | no bit collision |
| AW-first / W-first / same-cycle | write issued only when both latched, order-independent | 1 write assembled each |
| AR read | read command assembled from AR alone | ✓ |
| 4× WSTRB partial write | byte-lane mask 0001/0011/1010/1111 | every lane conserved (M-A) |
| RDATA round-trip | read returns 32-bit data | bit-for-bit (H-A) |
| Response codes | OKAY + DECERR (pa[63:32]!=0) | propagate on R/B |
| Single-outstanding | 2nd AW/AR while pending | **refused** until response completes |
| Source / dest reset mid-flight | in-flight txn dropped, bridge recovers | ✓ both sides |
| Stale-epoch response | epoch mismatch | dropped + first-fault; **pending preserved**; never driven to M11 |
| Epoch rollover | 0xFFFF+1 → 0x0000 | modeled |
| 1:1 correlation fuzz | 2000 random txns | exactly one response each; pending always cleared |

No scenario produced a dropped/doubled response, a lost byte-lane, or a stale beat reaching M11.

## 3. Semantic-contract gate evidence (M-B closure)

New **design-owned** deterministic gate `scripts/semantic_contract_gate.py` (NOT under
`.claude/**`) — the machine check that the hash-only freshness gate cannot perform.
Evidence: `mas/semantic_contract_gate_evidence.json` (tracked in `mas.json` outputs[]).

| Check | What it verifies | Result |
|---|---|---|
| C1 | every design `*.yaml` parses (`yaml.safe_load`) | PASS |
| C2 | M13 packet field-sums: request==120, response==51 (computed==declared==active) | PASS |
| C3 | M13 FSM instantiates two `cbb_req_ack_sync` with DataWidth 120 + 51 | PASS |
| C4 | AXI bidirectional conservation: WSTRB[3:0] fwd, RDATA[31:0] rev, direction flags | PASS |
| C5 | 64→32 PA narrowing guarded at M06 ingress (pa[63:32]==0 → DECERR) before truncation | PASS |
| C6 | epoch 16-bit in both mailboxes; legacy 2-bit `reset_epoch_o` not an active port | PASS |
| C7 | `system_registers.rdl` elaborates zero-error (systemrdl-compiler 1.32.2) | PASS |

**Gate has teeth (negative-tested):** an injected active `reset_epoch_o` port-row FAILs C6;
a wrong field-sum FAILs C2; dropping RDATA (H-A regression) FAILs C4. The gate is
**deterministic** — no wall-clock in the evidence, so its sha256 reaches a stable
fixed-point with `mas.json` (proven: identical bytes across two runs).

**Two-gate prerequisite (recorded in `mas.json` + interface YAML):** `ready-for-rtl` now
requires **BOTH** `freshness PASS` (byte-equality) **AND** `semantic-contract PASS`
(content). `verify_mas_outputs.py` remains explicitly hash-only.

- Freshness: `ok=true checked=128 drift=[] missing=[]`.
- Semantic-contract: `PASS 7/7`.
- Nix blank-field self-hash: `288b8ab9763a34662d7a90aab2c5f1851d3e04e3dee2c555f353772d3dcb1158`.

## 4. Files touched

**Domain (bba-architect, disjoint spec ownership) — 17 files:**
`mas/M13_hipi_ctrl_cdc_bridge/{MAS,FSM,datapath,tasks,verification,DFT}.md`,
`mas/M11_hipi_endpoint/{MAS,verification}.md`,
`mas/M06_ctrl_ingress_mux/{MAS,verification}.md`,
`mas/M05_system_csr/{MAS,FSM}.md`,
`mas/interfaces/axi4_lite_32.yaml`,
`arch_spec/SYS/clock_reset_crossing_matrix.yaml` (CDC-04 → two sub-crossings 04a/04b),
`mas/mas.md`, `mas/module_tree.md`, `mas/datapath/top_level_datapath.md`.

**Main agent:**
- `scripts/semantic_contract_gate.py` (new, design-owned validator), `mas/semantic_contract_gate_evidence.json` (new, gate evidence).
- `mas/mas.json`: M13 block → two-mailbox `instances` (120/51) with `_withdrawn_single_DataWidth_107` tombstone + `g3_round_c3e_2026_07_12` block (findings, PPA delta, 6 new assertions); two new outputs[] entries; all 197 non-self hashes + Nix self-hash recomputed.

**Tombstone discipline:** `73/75/103/107`, "8-bit status return", "no-return-data path",
and the legacy 2-bit `reset_epoch_o` are preserved in `>`-blockquote / `_withdrawn_*`
provenance in every touched file. The **active** contract contains only **120** and **51**
(grep-confirmed: no active `107`/`per_channel_packed_width` in M13/interface/CDC-matrix).

## 5. PPA

Second mailbox (51-bit response hold register) + request payload widened 107→120 (+13
bits). Area/power delta = **unknown / order_of_magnitude_only**; not a fabricated closed
number. CDC-04 `area_delta_vs_prior` updated from "none" (L-A) to the second-mailbox +
widened-payload delta with `area_delta_confidence: order_of_magnitude_only`. Re-anchor
post-synth under OI-PPA-001.

## 6. Residual OI (NOT in C3E scope — recorded, not fixed)

- **OI-C3E-01 (LOW, provenance-annotation):** `mas/mas.json` lines ~573 & ~592, inside the
  dated `g3_round_c2_2026_07_12` block, still state the **withdrawn** CRC9 golden vectors
  `V2=0x03B,V3=0x1D3,V4=0x107,V5=0x167` and "5 golden vectors unchanged" / "clean-check
  residual 0x000". These were withdrawn at C3C (correct active set `0x000/0x18C/0x1B1/0x00D/
  0x07F` is recorded at the C3C block ~line 2279). This is a stale **historical** sub-block,
  not the active contract, so it is out of the H-A/M-A/M-B/L-A/L-B scope of this round —
  flagged for a future provenance-annotation pass (mark those two strings as superseded).
- **OI-PPA-001 (carried):** M13 two-mailbox area/power to be re-anchored at post-synth.

## 7. Constraints honored

Read-only on RTL / `.claude/**` / `idea/`. Frozen `rtl/gpgpu/**` + `rtl/dram/**` = **0 git
diff**. No synthesis, no `bb-spec-review`, no residual ledger, no handoff open/close.
`ready-for-rtl` remains **CLOSED**. Analysis scripts (`/tmp/rev_c3e_txn.py`,
`/tmp/rev_c3e_rehash.py`) confined to `/tmp`; the only permanent new design file is the
semantic-contract validator + its evidence (both design-owned, tracked in `mas.json`).

## 8. Stop point

**G3 user gate.** C3E applied and independently verified: H-A + M-A + L-A + L-B closed in
spec; M-B closed by the new deterministic semantic-contract gate (PASS 7/7, negative-tested)
now a documented `ready-for-rtl` prerequisite alongside freshness (PASS). Field conservation
and the state model hold across all enumerated scenarios. **`ready-for-rtl` NOT opened.**

Per the spec-review iteration policy, the natural next step is a **fresh independent
recursive strict spec-review** (a separate round requiring explicit user authorization) —
NOT auto-started. Only after it passes strict (CRITICAL==0 && HIGH==0) and you separately
authorize the handoff should `ready-for-rtl` open. Awaiting your decision.
