---
title: "M04 security_policy_agent — FSM"
module_id: M04
status: complete
revision: "mas-v4-g3-fix-round-c3b-2026-07-12-fused-locked-cold-por-clarity-rd06"
---

# M04 security_policy_agent — FSM

## 1. State encoding (security lifecycle; 2-bit per SYS-037 — Round B clarifies 2'b11 handling)

| State | Encoding | Meaning |
|---|---|---|
| TEST | 2'b00 | factory/debug; all CSRs accessible; data-plane gated to debug aperture |
| DEV | 2'b01 | development; restricted CSRs; data-plane enabled |
| LOCKED | 2'b10 | production-locked; minimal CSR surface; data-plane enabled under aperture policy |
| (undefined) | 2'b11 | **illegal strap value — Round B fail-secure** — see §5; NOT a policy state |

The 2'b11 strap encoding is NOT a defined lifecycle state. Round B requires fail-secure handling: the M04 internal `lifecycle_q` register NEVER holds 2'b11; an observed strap==2'b11 is mapped to LOCKED (most restrictive) at the input, and a first-fault/telemetry flag is raised.

## 2. Transition table

| Current | Event | Next | Action |
|---|---|---|---|
| TEST | lifecycle_strap_i==DEV & unlock | DEV | raise first-fault (state change) |
| TEST | lifecycle_strap_i==LOCKED & unlock | LOCKED | permanent (one-way) |
| TEST | lifecycle_strap_i==2'b11 (Round B) | LOCKED | **fail-secure**: treat as LOCKED; raise first-fault to M05 cause=M04_INVALID_STRAP; assert invalid_strap_flag_o; permanent |
| DEV | lifecycle_strap_i==LOCKED & unlock | LOCKED | permanent (one-way) |
| DEV | lifecycle_strap_i==2'b11 (Round B) | LOCKED | **fail-secure**: treat as LOCKED; raise first-fault M04_INVALID_STRAP; assert invalid_strap_flag_o; permanent |
| LOCKED | any (incl. strap==2'b11) | LOCKED | permanent; one-way fuse |
| (any) | lifecycle_strap_i==2'b11 at cold-POR strap-sample (Round B) | LOCKED | **fail-secure entry**: the strap is sampled once at cold-POR EARLY_MGMT; if the sampled value is 2'b11, `lifecycle_q` is loaded with LOCKED (2'b10) directly; first-fault M04_INVALID_STRAP; invalid_strap_flag_o asserted |

## 3. Reset / alive entry
- Strap read at EARLY_MGMT; default LOCKED if strap invalid.
- **Round B:** "invalid" includes the 2'b11 encoding. The sampled strap is sanitized through a fail-secure function BEFORE being loaded into `lifecycle_q`:
  ```
  sampled_strap_q = lifecycle_strap_i;       // raw sample
  sanitized_strap = (sampled_strap_q == 2'b11) ? 2'b10 : sampled_strap_q;   // map 2'b11 -> LOCKED
  lifecycle_q <= sanitized_strap;            // NEVER holds 2'b11
  invalid_strap_flag_q <= (sampled_strap_q == 2'b11);  // telemetry flag, first-fault
  ```
- The first-fault to M05 (cause=M04_INVALID_STRAP) is raised ONCE at the sampling edge if `sampled_strap_q==2'b11`. The `invalid_strap_flag_o` is a sticky telemetry flag (cleared only by cold-POR).

## 4. Invariants
- LOCKED is one-way (cannot return to DEV/TEST). **Round C3B (RD-06, 2026-07-12) precision: LOCKED reached via security-fuse is PERMANENT across ALL cold-POR cycles (the blown fuse is immutable). LOCKED reached via strap 2'b10 OR via strap 2'b11 fail-secure-map clears at cold-POR ONLY IF the re-sampled strap is valid (2'b00/2'b01) AND no security fuse is blown — otherwise LOCKED persists. The live strap pad has NO effect on `lifecycle_q` between cold-POR edges (register-state held). See §5 fused-LOCKED block for the full one-way-fuse invariant.**
- Firewall decisions are monotonic with csr_aperture_policy.
- auth_result_o only deasserts on LOCKED violation.
- **Round B:** `lifecycle_q` NEVER holds 2'b11. The sanitized strap function maps 2'b11 → 2'b10 (LOCKED) at every load (cold-POR sample AND any runtime re-sample). The 2'b11 value is observable ONLY as the raw `lifecycle_strap_i` pad input and as the `invalid_strap_flag_o` telemetry — it is NEVER propagated to `lifecycle_o`, NEVER used to index aperture policy, and NEVER enters the §2 `clear_authorized_o` equation as 2'b11.
- **Round B:** Because 2'b11 maps to LOCKED, `clear_authorized_o` is forced to 0 in that case (consistent with §2: LOCKED always denies). M05 sees SLVERR (2'b10, frozen per M05 §7 RVD-04) on any FIRST_FAULT_CLEAR attempt, same as a genuine LOCKED strap.
- **Round C2 (RVD-02, 2026-07-12)**: `first_fault_clear_req` arrives from M05 (M05 MAS §10 / FSM §7), already AND-gated with the `clear_authorized_o` value that M04 exports. M04 does not consume the strobe — it only sources the qualifier. No M04 FSM change beyond this clarification.

## 5. Invalid-strap 2'b11 fail-secure path (Round B — REQ-M04-F07)

- **State encoding**: there is NO dedicated state for 2'b11; the sanitized function maps it to LOCKED (encoding 2'b10). This is the fail-secure design choice — the most restrictive defined state.
- **Entry action** (at strap-sample edge with sampled==2'b11): `lifecycle_q <= 2'b10` (LOCKED); raise first-fault to M05 cause=M04_INVALID_STRAP with the raw sampled value as evidence; assert `invalid_strap_flag_o` (sticky telemetry).
- **Exit action**: NONE — once sanitized to LOCKED at cold-POR, the lifecycle follows the LOCKED one-way-fuse invariant (no exit). `invalid_strap_flag_o` clears only on the next cold-POR.
- **Guard**: the fail-secure map fires whenever `sampled_strap_q == 2'b11`. It does NOT fire for 2'b00/2'b01/2'b10.
- **Timeout**: NONE — the map is combinational at the sample edge; no wait state.
- **Recovery**: NONE in-field — the strap is a hardware pad; if it reads 2'b11 the design assumes a board-level fault and refuses to leave LOCKED. The next cold-POR re-samples; if the strap is now valid, the new sample is honored (LOCKED→LOCKED stays; but a fresh TEST/DEV boot would proceed only if the strap now decodes validly at cold-POR — see note below).
- **Terminal behavior**: identical to LOCKED. The only externally-visible difference is the `invalid_strap_flag_o` telemetry and the M05 first-fault record.
- **Note on LOCKED permanence**: because 2'b11 maps to LOCKED and LOCKED is a one-way fuse, a strap that glitches from 2'b11 → 2'b00 after cold-POR does NOT take the device out of LOCKED (LOCKED is held by `lifecycle_q`, not by the live strap). This is the intended fail-secure behavior.
- **Round C3B (RD-06, 2026-07-12) — fused LOCKED is NOT downgradable by a cold-POR strap re-sample; one-way-fuse invariant restated precisely**: once LOCKED is latched (whether via strap 2'b11→fail-secure-map, OR via strap 2'b10 → LOCKED directly, OR via the security-fuse blown → LOCKED unconditionally), `lifecycle_q == LOCKED` is held by the REGISTER STATE, NOT by the live strap value. The cold-POR re-samples the strap, but the re-sample outcome is governed by the following precise one-way-fuse rules:
  - **LOCKED reached via SECURITY-FUSE is PERMANENT across ALL cold-POR cycles.** If the security fuse is blown (a one-time programmable element), the fuse bit is immutable — it forces LOCKED at every cold-POR boot regardless of what the strap samples. There is NO cold-POR path that clears a blown security-fuse LOCKED. This is the strongest one-way-fuse case.
  - **LOCKED reached via strap 2'b10 (direct LOCKED) clears ONLY at cold-POR IF (a) the cold-POR re-samples a valid strap value (2'b00 TEST or 2'b01 DEV), AND (b) NO security fuse is blown.** If both conditions hold, the new sample loads (TEST or DEV) and LOCKED is exited. If either condition fails (the strap re-samples 2'b10 / 2'b11, OR the security fuse is blown), LOCKED persists.
  - **LOCKED reached via strap 2'b11 (fail-secure map to LOCKED) follows the same rule as strap 2'b10 LOCKED**: it clears at cold-POR IF (a) the re-sampled strap is valid (2'b00/2'b01/2'b10) AND (b) no security fuse is blown. A re-sample of 2'b11 re-maps to LOCKED (so LOCKED stays); a re-sample of 2'b10 stays LOCKED; only a re-sample of 2'b00/2'b01 with no fuse blown exits LOCKED.
  - **Strap 2'b11 → LOCKED at cold-POR does NOT downgrade to TEST/DEV on the SAME cold-POR cycle**: the fail-secure map fires on the sampled value; if the sample is 2'b11, the loaded value is LOCKED on that boot. A future cold-POR with a now-valid strap may load TEST/DEV (per the strap-2'b10/2'b11 rule above), but the SAME cold-POR that sampled 2'b11 loads LOCKED (no mid-boot re-sample).
  - The **register-state invariant** is: `lifecycle_q` is loaded ONLY at the cold-POR strap-sample edge (combinational through the fail-secure sanitize function), with the security-fuse override forcing LOCKED regardless of the strap. Between cold-POR edges, `lifecycle_q` is held by the register (the live strap pad has NO effect on `lifecycle_q` between cold-POR edges). This is why a live strap glitch (e.g. 2'b11 → 2'b00 after cold-POR) does NOT take the device out of LOCKED — the register holds LOCKED until the next cold-POR.
  - The §5 ambiguity "Recovery: the next cold-POR re-samples; if the strap is now valid, the new sample is honored (LOCKED→LOCKED stays; but a fresh TEST/DEV boot would proceed only if the strap now decodes validly at cold-POR)" is RESOLVED: the phrase "LOCKED→LOCKED stays" applies ONLY when the re-sample is 2'b10/2'b11 OR the security fuse is blown; the phrase "a fresh TEST/DEV boot would proceed only if the strap now decodes validly at cold-POR" is the strap-2'b10/2'b11→TEST/DEV exit path AND requires no security fuse blown. The security-fuse-blown case is PERMANENT and overrides any strap re-sample.

## 6. Per-arc REQ / assertion / directed-test mapping (Round B)

| Arc | REQ | Assertion ID | Directed test |
|---|---|---|---|
| strap-sample 2'b11 → lifecycle_q=LOCKED | REQ-M04-F07 | assert_m04_invalid_strap_maps_to_locked_8 | m04_invalid_strap_maps_to_locked |
| lifecycle_q NEVER holds 2'b11 | REQ-M04-F07 | assert_m04_lifecycle_never_2b11_9 | m04_lifecycle_never_2b11 |
| strap 2'b11 raises first-fault M04_INVALID_STRAP | REQ-M04-F07 | assert_m04_invalid_strap_first_fault_10 | m04_invalid_strap_first_fault |
| strap 2'b11 forces clear_authorized_o=0 (via LOCKED) | REQ-M04-F06/F07 | assert_m04_invalid_strap_denies_clear_11 | m04_invalid_strap_denies_clear |
| invalid_strap_flag_o sticky (clears only on cold-POR) | REQ-M04-F07 | assert_m04_invalid_strap_flag_sticky_12 | m04_invalid_strap_flag_sticky |
| LOCKED held across post-POR strap glitch 2'b11→2'b00 | REQ-M04-F01/F07 | assert_m04_locked_holds_across_strap_glitch_13 | m04_locked_holds_across_strap_glitch |
| Fused-LOCKED one-way-fuse invariant (security-fuse permanent; strap-LOCKED cold-POR-exit gated by no-fuse) (RD-06) | REQ-M04-F01/F07 | assert_m04_fused_locked_one_way_fuse_rd06_14 | m04_fused_locked_one_way_fuse_rd06 |
