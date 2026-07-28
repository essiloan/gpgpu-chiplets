---
title: "D2D Traffic Class ↔ CN Mapping (TC_CTRL/TC_WR/TC_RD/TC_RAS; not standard VC/CN)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-round-c3b-2026-07-12-rc16"
parent_authority: "d2d_transport_profile.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md §Project traffic classes 与标准 CN 映射"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-003, SYS-012, SYS-034"
owning_sys_ids: [SYS-003, SYS-012, SYS-034]
owner_role: d2d_architect
verification_method:
  - "class-to-CN mapping assertion"
  - "saturation test: TC_CTRL/TC_RAS progress under TC_WR/TC_RD saturation"
  - "forbidden-term scan: TC_* never described as standard VC/CN"
  - "naming/profile audit"
implementation_status: authoritative
evidence_status: architecture-target
supersede_note_rc16_2026_07_12: |
  RC-16 FROZEN 2026-07-12 SUPERSEDES the prior revision's claim that "TC_CTRL highest priority".
  The authoritative scheduler order is: TC_RAS = strict-highest; TC_CTRL = round-robin BELOW
  TC_RAS (TC_CTRL competes equally with TC_WR and TC_RD in the round-robin pool; TC_CTRL is
  NOT strict-highest itself). The "TC_CTRL highest priority" text in §2 / §3 of the prior
  revision (arch-v2-g2-strict-rebuild) was WRONG and is corrected in this revision. The
  round-robin BELOW TC_RAS language elsewhere (hipi_standard_profile_matrix.yaml,
  d2d_transport_profile.md §3, M11 MAS/FSM) was already correct and is unchanged.
---

# D2D Traffic Class ↔ CN Mapping

> **RC-16 SUPERSEDE NOTICE (2026-07-12)**: the prior revision (arch-v2-g2-strict-rebuild) said in §2 that TC_CTRL has "yes (highest priority)" and in §3 that "TC_CTRL and TC_RAS MUST have independent queue/reserved progress" with TC_CTRL listed as having an independent queue at "highest priority". That was WRONG. The authoritative scheduler order (frozen A.5 2026-07-11 and re-frozen RC-16 2026-07-12) is: **TC_RAS = strict-highest; TC_CTRL = round-robin BELOW TC_RAS** (competes equally with TC_WR/TC_RD; NOT strict-highest itself). The corrected table is below.

## 1. Standard fact vs project profile vs implementation parameter

- **Standard fact** (GB/T 46280.2): AXI adapter uses 128-bit data units, Packet = 256 bit, CN fixed to 0/1/2/3/4/5 = padding/AW/AR/WDATA/RDATA/WRSP. PAIF `ready=1` = backpressure.
- **Project profile**: HIPI-only, AXI-only, PAIF 768-bit, 48-byte Flit payload, CRC9+ARQ (no ECC10/FEC), 2.5D NRZ, 4 TX + 4 RX lanes, 32 data IO + 1 repair IO per lane, 8 Gbit/s/IO, serial sideband.
- **Project internal policy**: 4 TC classes (below); bulk/control split; sideband-before-data; compatibility fail-closed; GPGPU-to-DRAM non-path; management/RAS independent progress.
- **Implementation parameters (OI-HIPI-001..003)**: CPIF serialization, replay-buffer depth, credit depth, bump/clock map, SI/PI.

## 2. Project traffic classes

| TC | Purpose | Standard-side channel | Standard CN | Ordering | Independent queue | Scheduler priority (RC-16 FROZEN 2026-07-12) |
|---|---|---|---|---|---|---|
| TC_CTRL | identity/profile, manifest/policy status, descriptor, doorbell, completion, CSR, authorized debug control | AXI by op | 1/3/5 or 2/4 | strictly ordered per control sequence | yes (independent queue) | **round-robin BELOW TC_RAS** (competes equally with TC_WR/TC_RD; NOT strict-highest itself — the prior "yes (highest priority)" text was WRONG and is corrected by RC-16) |
| TC_WR | host model/weight/input load to lifecycle-allowed DRAM aperture | AXI AW/WDATA/WRSP | 1/3/5 | ordered per HIPI transaction sequence | shared with TC_RD bulk | round-robin BELOW TC_RAS |
| TC_RD | result readback, status snapshot, authorized trace readout | AXI AR/RDATA | 2/4 | ordered per HIPI transaction sequence | shared with TC_WR bulk | round-robin BELOW TC_RAS |
| TC_RAS | first-fault, link degrade, thermal/watchdog, reset/recovery, security alert | link-local sideband + privileged CSR read; no default custom Packet | n/a (sideband) | independent event queue | yes (NOT blocked by TC_WR/TC_RD) | **strict-highest (A.5 FROZEN 2026-07-11; RC-16 FROZEN 2026-07-12)** — provably never blocked by TC_CTRL/TC_WR/TC_RD saturation |

## 3. Forward-progress contract (SYS-003, SYS-012)

- TC_RAS MUST have independent queue/reserved progress and is strict-highest (A.5; RC-16 FROZEN 2026-07-12). TC_CTRL has an independent queue (separate from TC_WR/TC_RD bulk) but competes in the round-robin pool BELOW TC_RAS — it is NOT strict-highest itself. The prior text that said "TC_CTRL highest priority" was WRONG and is corrected.
- TC_RAS MUST NOT be exhausted by TC_CTRL/TC_WR/TC_RD saturation (TC_RAS only needs a free slot in its own 8-entry queue).
- TC_CTRL has its own independent 8-entry queue (it is never blocked by TC_WR/TC_RD bulk occupancy), but its scheduler arbitration is round-robin BELOW TC_RAS at the same priority-level as TC_WR/TC_RD.
- Project credit (if implemented) is implementation profile; jointly verified with PAIF backpressure, ARQ buffer, reset/retrain.

## 4. Prohibited (SYS-034)

- Describing TC_* as standard CN/VC encodings.
- Inventing per-transaction custom CN.
- Blocking TC_RAS under TC_CTRL/TC_WR/TC_RD saturation (TC_RAS is strict-highest).
- Default custom Packet path for TC_RAS.
- **RC-16 FROZEN 2026-07-12**: claiming TC_CTRL is "highest priority" or strict-highest. TC_CTRL is round-robin BELOW TC_RAS (competes equally with TC_WR/TC_RD).

## 5. Verification

- Class-to-CN mapping assertions on every AXI transaction crossing HIPI.
- Saturation test: TC_WR/TC_RD fully saturated; TC_CTRL doorbell still accepted (TC_CTRL has its own queue but competes in the RR pool BELOW TC_RAS); TC_RAS sideband event still observed and served within 1 cycle (strict-highest).
- **RC-16 directed test**: under saturated TC_CTRL + TC_WR + TC_RD (no TC_RAS traffic), verify TC_CTRL/TC_WR/TC_RD get equal round-robin service (TC_CTRL does NOT preempt TC_WR/TC_RD); inject a TC_RAS Flit → verify TC_RAS wins within 1 cycle.
- Naming/profile audit: no document describes TC_* as standard VC/CN; no document describes TC_CTRL as "strict-highest" or "highest priority" (RC-16).
