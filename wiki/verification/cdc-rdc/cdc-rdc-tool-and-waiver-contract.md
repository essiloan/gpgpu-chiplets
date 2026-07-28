---
title: CDC RDC Tool and Waiver Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness CDC RDC verification
source_links:
  - "local:.claude/skills/bb-check-cdc/SKILL.md"
  - "local:wiki/cbb/sync/req-ack-handshake-cdc-contract.md"
  - "local:wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md"
  - "url:https://www.accellera.org/downloads/standards/clock-domain-crossing"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, cdc, rtl]
topic_tags: [area/verification, concept/cdc, concept/rdc, concept/waiver]
confidence: high
---

# CDC RDC Tool and Waiver Contract

## Decision

CDC/RDC evidence is mandatory whenever the design has multiple clocks, asynchronous resets, generated clocks, or wrapper boundaries crossing clock/reset domains. Simulation assertions do not replace CDC/RDC analysis.

## Approved Crossing Patterns

| pattern | use |
|---|---|
| two-flop synchronizer | single-bit slow control crossing. |
| request/acknowledge handshake | sparse control transfer requiring acknowledgement. |
| async FIFO with Gray pointers | ordered data transfer between unrelated clocks. |
| reset synchronizer | asynchronous assert, synchronous release in destination domain. |
| reset domain controller | architecture-level reset ordering and drain policy. |

## Waiver Record

```yaml
cdc_waiver:
  id:
  path:
  from_clock:
  to_clock:
  crossing_pattern:
  evidence:
  owner:
  expiration:
  reason:
```

## Waiver Rules

- A waiver must identify an approved CBB or explicit architectural reason.
- A waiver without owner and expiration is invalid.
- A waiver for a data bus without FIFO/handshake evidence is invalid.
- A reset crossing waiver must describe reset assertion and release relationship.
- Waived findings are still reviewed evidence, not proof that the design is correct.

## GPGPU Chiplet Focus

Check at least:

- HIPI/link clock to logic clock;
- logic clock to DRAM/VIP clock if split;
- debug/test clock paths;
- reset-during-outstanding drain interactions;
- management CSR path crossing into accelerators.

