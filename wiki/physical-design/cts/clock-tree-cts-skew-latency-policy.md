---
title: Clock Tree CTS Skew Latency Policy
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness CTS clock root skew and latency
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://openroad.readthedocs.io/en/latest/main/src/cts/README.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [cts, sta, physical-design]
topic_tags: [area/physical-design, concept/clocking, concept/cts]
confidence: high
---

# Clock Tree CTS Skew Latency Policy

## Scope

CTS must preserve the architecture clock/reset model and produce timing evidence. This note
applies to the Phase A `clk_sys`-centered design and any later clocks added by MAS.

## Inputs Before CTS

| Input | Required status |
|---|---|
| Clock list | MAS and SDC agree on clock names, periods and generated clocks. |
| Reset policy | Async/sync reset behavior documented and verified. |
| Clock roots | Floorplan/pin plan identifies stable clock entry points. |
| Clock gating | Explicit RTL/library support; no hidden insertion without verification plan. |
| Exceptions | CDC and STA exceptions reviewed before CTS. |

## CTS Metrics

```yaml
cts_report:
  clocks:
    - name:
      period_ns:
      insertion_delay_ns:
      skew_ns:
      sink_count:
      buffer_count:
      max_transition:
      max_cap:
  hold_risk:
  useful_skew_used:
  limitations:
```

## Review Rules

- A generated clock must be named in SDC and the CDC inventory.
- CTS hold fixes must be reflected in post-CTS hold timing.
- Useful skew is an optimization, not a substitute for invalid constraints.
- Reset nets are not clocks; do not route reset assumptions through CTS language.
- If CTS cannot run due to Innovus license blockers, record it as blocked rather than estimated.

## GPGPU-Specific Risks

- The frozen GPGPU hierarchy may contain assumptions about clock distribution that wrappers cannot change.
- Wide datapaths can create local skew/hold pressure after placement.
- Debug/lifecycle clocking must not depend on HIPI data-path readiness.

