---
title: Error Response Fault Attribution and Containment Interface
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets fault attribution interface
source_links:
  - "local:wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local:wiki/design-patterns/events/interrupt-alert-doorbell-and-fault-event-pattern.md"
  - "url:https://csrc.nist.gov/pubs/sp/800/160/v1/r1/final"
  - "url:https://csrc.nist.gov/publications/detail/sp/800-193/final"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/verification"
  - "concept/security-domain"
  - "concept/ras"
  - "concept/fault"
confidence: high
---

# Error Response Fault Attribution and Containment Interface

## Decision

Every denied, unsupported, timed-out or target-failing transaction shall produce a deterministic local response and an attributable fault record. The interface must make the requester, region, operation and containment action visible.

## Fault Record

```yaml
fault_record:
  valid:
  sequence_id:
  requester_id:
  security_domain:
  operation: read | write | command | debug | reset | other
  address:
  region:
  channel:
  response: okay | decerr | slverr | timeout | poisoned | rejected
  severity: info | recoverable | fatal | security
  containment: none | command_fail | requester_block | fabric_reset | lifecycle_escalation
  first_fault_sticky:
  last_fault_overwrite:
```

## Response Policy

| source of error | bus/ABI response | fault class |
|---|---|---|
| decode hole | DECERR or rejected command | address/decode |
| permission denied | DECERR/SLVERR or rejected command | security |
| target internal fault | SLVERR or poisoned completion | target fault |
| timeout/backpressure | timeout completion and alert if severe | liveness |
| unsupported operation | rejected command/status | capability |
| reset during active command | killed/poisoned completion | reset containment |

## Containment Rules

- Default action for a single command fault is command fail and fault record, not global reset.
- Security/lifecycle violations may escalate to alert and debug lock.
- Fatal fabric timeout may block new doorbells until privileged clear/reset.
- First-fault is sticky; last-fault may update for debug.
- Fault clear authority must match severity.

## Verification Hooks

1. Each requester is denied at least one forbidden region.
2. Decode hole returns deterministic response and logs address/requester.
3. Timeout produces completion failure and increments timeout counter.
4. Security fault cannot be cleared by unprivileged event clear.
5. First-fault is preserved across repeated errors.

