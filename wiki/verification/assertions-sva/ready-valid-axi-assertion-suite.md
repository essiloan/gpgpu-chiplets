---
title: Ready Valid and AXI Assertion Suite
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness AXI ready-valid assertions
source_links:
  - "local:wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
  - "local:wiki/protocols/bus/axi-protocol-checker-coverage-and-negative-tests.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl]
topic_tags: [area/verification, concept/assertions, concept/axi, concept/valid-ready]
confidence: high
---

# Ready Valid and AXI Assertion Suite

## Purpose

This suite defines project-local assertion families for valid-ready streams and AXI-profile channels used around the GPGPU wrapper, HIPI endpoint, AXI fabric and DRAM wrapper.

## Ready-Valid Safety Properties

| property | meaning |
|---|---|
| payload stable while stalled | `valid && !ready` holds payload until handshake. |
| no unknown handshake | valid/ready are known after reset release. |
| no drop | accepted request eventually enters a tracked queue or completion path. |
| no duplicate | one accepted request produces at most one completion unless protocol says otherwise. |
| no combinational loop assumption | ready must not depend combinationally on downstream valid through a loop. |

## AXI Channel Properties

| channel | checks |
|---|---|
| AW | address stable while stalled, legal burst/size/profile, ID allocated. |
| W | data/strobe stable while stalled, nonzero strobe for writes, last aligns with length. |
| B | response only for issued write, ID matches outstanding write. |
| AR | address stable while stalled, legal burst/size/profile, ID allocated. |
| R | response only for issued read, ID matches, last aligns with expected beat count. |

## Adapter-Specific Checks

- Source ID is not reused while an older transaction is still outstanding.
- AXI ID mapping is injective within the configured outstanding window.
- Unsupported burst or width mode is rejected or statically impossible.
- Decode miss returns an error response and does not update memory scoreboard.
- Backpressure on one channel does not corrupt another channel.

## Coverage Companion

Every assertion family should have at least one cover or directed test showing the relevant state is reachable:

| assertion family | cover example |
|---|---|
| stall stability | valid high while ready low for at least 2 cycles. |
| response matching | two outstanding IDs complete in allowed order. |
| decode error | reserved address produces error response. |
| write strobe | partial and full strobe writes observed. |

