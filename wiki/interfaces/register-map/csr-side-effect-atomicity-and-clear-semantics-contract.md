---
title: CSR Side Effect Atomicity and Clear Semantics Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets CSR side effects
source_links:
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:wiki/design-patterns/register-map/register-schema-side-effect-and-versioning-pattern.md"
  - "url:https://www.accellera.org/downloads/standards/systemrdl"
  - "url:https://opentitan.org/book/util/reggen/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/register-map"
  - "concept/csr"
  - "concept/side-effect"
confidence: high
---

# CSR Side Effect Atomicity and Clear Semantics Contract

## Decision

Every CSR field that triggers action, clears status or reports sticky state shall declare side-effect semantics in the single source register description. Markdown-only side-effect definitions are not sufficient for RTL handoff.

## Field Classes

| class | example | rule |
|---|---|---|
| RO live | busy, link state | sampled status, no clear side effect |
| RO sticky | first-fault valid | preserved until privileged clear/reset policy |
| RW control | enable bit | ordinary state, reset value required |
| W1C status | interrupt pending | write 1 clears selected bits, write 0 no effect |
| WO pulse | doorbell, reset request | side-effecting write, readback not meaningful |
| RW1S/RW1C pair | mask/set/clear | recommended for concurrent software/hardware updates |
| locked | lifecycle/debug controls | writable only in allowed lifecycle state |

## Atomicity Rules

- Doorbell capture must atomically sample descriptor version/sequence or reject the command.
- W1C status fields must not share a word with unrelated RW controls unless atomic update behavior is documented.
- Hardware-set and software-clear bits need deterministic priority when events race with clear.
- Multiword descriptors require a valid/version protocol or shadow capture.
- Read-to-clear is discouraged for fault-critical state because debug reads can destroy evidence.

## Required Metadata

```yaml
csr_field:
  name:
  access:
  reset:
  side_effect: none | pulse | w1c | sticky | shadow_capture | lockable
  hw_update_priority: hw_wins | sw_wins | illegal_race
  privilege:
  lifecycle_gate:
  clear_affects:
  verification:
    - reset_default
    - side_effect
    - race
```

## Verification Hooks

1. Reset default readback matches generated source.
2. Doorbell write captures exactly one command token.
3. Hardware event and W1C clear race follows documented priority.
4. Locked field write is denied in production/debug-locked state.
5. Generated RAL/header/Markdown agree on access type and side effect.

