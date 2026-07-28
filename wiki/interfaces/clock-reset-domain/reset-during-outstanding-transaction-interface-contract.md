---
title: Reset During Outstanding Transaction Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets reset outstanding transactions
source_links:
  - "local:wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md"
  - "local:wiki/interfaces/streaming-handshake/credit-outstanding-and-backpressure-interface-contract.md"
  - "local:wiki/design-patterns/noc/axi-fabric-ordering-qos-and-backpressure-pattern.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "synthesis"
topic_tags:
  - "area/rtl"
  - "area/verification"
  - "concept/reset"
  - "concept/outstanding-credit"
  - "concept/interface-contract"
confidence: high
---

# Reset During Outstanding Transaction Interface Contract

## Decision

Reset behavior with outstanding transactions must be a documented interface policy. A reset shall not silently leak credits, lose fault evidence, or let stale responses corrupt the next command epoch.

## Reset Classes

| class | scope | expected behavior |
|---|---|---|
| cold reset | whole subsystem | clear interface state, record reset cause |
| soft command reset | command/adapter only | cancel or poison active command |
| fabric recovery reset | interconnect/adapters | drain or block new issues until safe |
| debug/test reset | debug/DFx plane | preserve or snapshot fault evidence as defined |

## Outstanding Policy Options

| policy | when allowed | notes |
|---|---|---|
| drain | target can complete bounded outstanding work | preferred for controlled reset |
| cancel | requester/target supports safe cancellation | requires no stale response risk |
| poison | completion/fault path records killed transaction | useful for command reset |
| block reset | reset request waits for idle | simple but needs timeout |

Every interface chooses one policy per reset class.

## Epoch Rule

Interfaces with responses after reset shall carry an epoch, context valid bit or equivalent stale-response filter. A response from a previous epoch must be discarded or converted into a fault according to policy.

## Required MAS Fields

```yaml
reset_policy:
  reset_name:
  affects_interfaces:
  outstanding_policy: drain | cancel | poison | block_reset
  timeout_cycles:
  fault_code:
  preserve_first_fault:
  epoch_filter:
```

## Verification Hooks

1. Assert reset with one live read and one live write.
2. Confirm credit counters return to zero or poisoned state.
3. Confirm completion/fault reports killed/reset command.
4. Inject stale response after reset and confirm it cannot complete a new command.
5. Check reset cause register after release.

