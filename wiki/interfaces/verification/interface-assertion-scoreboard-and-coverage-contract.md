---
title: Interface Assertion Scoreboard and Coverage Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets interface verification
source_links:
  - "local:wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
  - "local:wiki/interfaces/streaming-handshake/valid-ready-streaming-interface-contract.md"
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/verification"
  - "area/rtl"
  - "concept/assertions"
  - "concept/scoreboard"
  - "concept/interface-contract"
confidence: high
---

# Interface Assertion Scoreboard and Coverage Contract

## Decision

Every durable interface contract shall have a matching verification contract. Phase A can use directed tests, SVA-style assertions and lightweight scoreboards before a full UVM environment, but the required checks must be named in MAS.

## Assertion Families

| family | examples |
|---|---|
| handshake | valid payload stable while stalled, no drop, ready/valid no-loop assumption |
| AXI profile | unsupported burst rejected, response ordering, no unknown width/ID mismatch |
| register side effect | W1C clear, doorbell pulse, locked write denial, reset defaults |
| flow control | credit not underflow/overflow, no response without outstanding request |
| reset | reset-during-outstanding drains/cancels/poisons per policy |
| security/fault | forbidden region denied, first-fault sticky, alert privilege clear |

## Scoreboards

| scoreboard | tracks |
|---|---|
| command scoreboard | descriptor sequence, doorbell acceptance, completion/fault |
| AXI outstanding scoreboard | ID/source/address/operation/response |
| fault scoreboard | first-fault, last-fault, clear authority |
| DMA ownership scoreboard | host/device ownership state and buffer visibility |
| event scoreboard | event set, interrupt pending, clear, completion ack |

## Coverage Items

```yaml
interface_coverage:
  positive:
    - valid command completes
    - in-range AXI read/write
    - polling completion path
  negative:
    - decode miss
    - permission denied
    - unsupported capability bit
    - doorbell while busy
  stress:
    - randomized backpressure
    - credit full
    - reset during outstanding
```

## Done Criteria

- Each interface note has at least one assertion or directed test hook.
- Each fault response has a negative test.
- Each side-effecting CSR has a reset and side-effect test.
- Scoreboard field names match MAS and generated register source.
- Unimplemented deferred features have negative tests or capability bits proving they are absent.

