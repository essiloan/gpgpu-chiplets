---
title: AXI Outstanding ID Scoreboard Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness AXI outstanding scoreboard
source_links:
  - "local:wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md"
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl]
topic_tags: [area/verification, concept/scoreboard, concept/axi, concept/outstanding-transaction]
confidence: high
---

# AXI Outstanding ID Scoreboard Contract

## Purpose

The AXI outstanding ID scoreboard is the reference model for wrapper and adapter tests that translate local source IDs into AXI IDs and return responses to the correct requester.

## State Model

```yaml
outstanding_entry:
  source_id:
  axi_id:
  op: read | write
  addr:
  beats_expected:
  beats_seen:
  byte_mask:
  issue_cycle:
  expected_response:
```

## Required Checks

| check | failure caught |
|---|---|
| allocate before response | response without request. |
| ID/source uniqueness | aliasing two requesters to one response slot. |
| beat count | missing or extra R/W beat. |
| last alignment | early or late `LAST`. |
| response class | OKAY/SLVERR/DECERR mismatch. |
| drain on reset | stale response after reset. |

## Stimulus Requirements

- Single read and single write.
- Back-to-back same source ID operations if architecture allows.
- Two different source IDs active concurrently.
- Response order variation within allowed AXI profile.
- Decode error and slave error response.
- Reset with at least one request outstanding.

## Report Fields

```yaml
scoreboard_axi:
  max_outstanding_observed:
  mismatches:
  unexpected_responses:
  stale_after_reset:
  coverage:
    read_ids:
    write_ids:
    error_responses:
```

## Integration

The scoreboard may be implemented in SystemVerilog or C++. Its external behavior must match the same evidence contract so `test_report.json` can consume it without knowing the TB language.

