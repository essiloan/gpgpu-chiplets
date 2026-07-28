---
title: Retiming Boundary and Equivalence Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness retiming and equivalence policy
source_links:
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/wiki/synthesis/verification/lec-cdc-rdc-and-netlist-simulation-contract.md"
  - "https://github.com/berkeley-abc/abc"
  - "https://www.synopsys.com/implementation-and-signoff/signoff/formality-equivalence-checking.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/conformal-equivalence-checker-ds.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, synthesis, verification]
topic_tags: [area/eda-tools, concept/retiming, concept/lec, concept/synthesis]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Retiming Boundary and Equivalence Contract

## Decision

Retiming is a controlled optimization, not a default fix. It may be used only on approved wrapper/adapter logic and requires equivalence, reset, CDC/RDC and debug-observability review.

## Allowed Scope

| logic | retiming policy |
|---|---|
| TL-like-to-AXI adapter wrapper | allowed after protocol latency review. |
| CSR/register block | generally avoid; register-map visibility must remain stable. |
| AXI crossbar glue | allowed only if ordering and outstanding semantics remain visible. |
| frozen GPGPU core | prohibited. |
| DRAM AXI VIP internals | prohibited. |
| security/lifecycle/debug state | prohibited unless explicitly re-architected. |

## Retiming Request Record

```yaml
retiming_request:
  id: SYN-RET-###
  hierarchy:
  reason: timing | area | power
  allowed_registers:
  forbidden_registers:
  reset_policy:
  protocol_latency_effect:
  debug_visibility_effect:
  lec_plan:
  verification_tests:
```

## Review Questions

- Does the transform cross an architectural interface boundary?
- Does it move registers with externally visible latency?
- Does it change reset state or reset release ordering?
- Does it break assertions that sample pipeline stages?
- Can Conformal prove equivalence under the selected settings?
- Does the MAS latency contract need an update?

## Evidence Requirements

| evidence | required |
|---|---|
| before/after timing path | yes. |
| retimed hierarchy list | yes. |
| LEC result | yes. |
| CDC/RDC rerun if boundaries changed | yes. |
| protocol regression | yes for AXI/HIPI/command paths. |
| MAS update | required if latency changes. |

## Rejection Criteria

Retiming is rejected if it touches frozen core internals, hides debug registers, changes software-visible behavior, breaks LEC, or is proposed only because SDC exceptions were misused.

