---
title: IEEE 1801 UPF Power Domain Policy
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness low-power intent planning
source_links:
  - "https://www.accellera.org/"
  - "https://www.globenewswire.com/news-release/2025/03/19/3045618/0/en/accellera-announces-ieee-standard-1801-2024-is-available-through-ieee-get-program.html"
  - "local:/home/s8/Babel/wiki/physical-design/power-plan/pdn-ring-stripe-power-intent-contract.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [architecture, power-plan, verification, physical-design]
topic_tags: [area/physical-design, concept/upf, concept/power-domain]
confidence: medium
---

# IEEE 1801 UPF Power Domain Policy

## Scope

IEEE 1801 / UPF is the standard family for low-power design intent. This project does not
currently have a complete UPF signoff flow. Use UPF concepts for power-domain discipline and
only add executable UPF/CPF collateral when architecture, RTL and tool support agree.

## Phase A Policy

| Topic | Policy |
|---|---|
| Default domains | One always-on logic domain unless PRD/arch/MAS defines more. |
| GPGPU power gating | Not allowed as an implicit PD optimization; requires wrapper-level state retention and verification plan. |
| DRAM VIP/model | Do not define product DRAM PHY power states for a functional VIP. |
| HIPI endpoint | Link lifecycle states may exist architecturally; power switches require explicit RTL/control support. |
| Isolation/level shifting | Do not instantiate or claim without domain crossings and power intent. |
| Retention | Requires retention register list, reset interaction and tests. |

## Required Before Multi-Domain PD

```yaml
power_intent_readiness:
  domains:
  supplies:
  power_states:
  isolation_rules:
  level_shifter_rules:
  retention_rules:
  control_registers:
  verification_tests:
  physical_cells_available:
  tool_flow:
```

## Evidence Rules

- A power-domain diagram is not power intent.
- UPF/CPF syntax without RTL-controlled state transitions is not enough.
- Physical power switches, isolation cells and level shifters require library support and reports.
- If UPF is used, verification and PD must cite the same power-state names.

## Current Recommendation

For `gpgpu_chiplets` Phase A, keep the implementation single-domain and always-on. Record
power-management hooks as architecture and verification obligations, not as completed low-power
implementation.

