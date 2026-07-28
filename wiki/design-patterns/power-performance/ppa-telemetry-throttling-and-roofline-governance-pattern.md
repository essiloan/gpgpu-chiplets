---
title: PPA Telemetry Throttling and Roofline Governance Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets ppa governance
source_links:
  - "local:wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md"
  - "local:wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md"
  - "local:wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md"
  - "url:https://mlcommons.org/benchmarks/inference/"
  - "url:https://crd.lbl.gov/departments/computer-science/par/research/roofline/"
  - "url:https://opentitan.org/book/hw/top_earlgrey/ip_autogen/pwrmgr/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
topic_tags:
  - "area/chiplet"
  - "area/computer-architecture"
  - "concept/ppa"
  - "concept/telemetry"
  - "concept/roofline"
confidence: high
---

# PPA Telemetry Throttling and Roofline Governance Pattern

## Purpose

This pattern connects performance, power and area decisions to measurable telemetry and workload targets. It avoids adding optimization features without evidence.

## PPA Governance Loop

```text
workload target
  -> roofline and traffic estimate
  -> architecture budget
  -> RTL counters and assertions
  -> synthesis/physical reports
  -> regression trend
  -> accept/defer/tune decision
```

## Architecture Budgets

| budget | required fields |
|---|---|
| throughput | target tokens/s, batch, precision, sustained bandwidth |
| latency | TTFT, command latency, completion latency, management latency |
| bandwidth | host load/readback, GPGPU DRAM read/write, management traffic |
| storage | weights, KV cache, workspace, result and debug buffers |
| timing | target clock, critical partitions and pipeline cuts |
| area | wrapper/fabric/counter/register overhead budget |
| power proxy | toggle counters, active cycles, clock-gating enable, throttling events |

## Telemetry Set

| telemetry | reason |
|---|---|
| `active_cycles` | denominator for utilization and throttling. |
| `stall_mem_cycles` | separates memory-bound from compute-bound behavior. |
| `dram_read_bytes` / `dram_write_bytes` | supports roofline and bandwidth checks. |
| `host_load_bytes` / `host_read_bytes` | separates model load from inference. |
| `cmd_latency_cycles` | host-visible launch overhead. |
| `completion_latency_cycles` | result visibility and polling overhead. |
| `throttle_cycles` | thermal/power policy hook, even if behavioral in Phase A. |
| `clock_gate_cycles` | low-power opportunity and control sanity. |

## Throttling Policy

| trigger | Phase A behavior |
|---|---|
| management-requested throttle | stop accepting new commands; allow current command policy to decide drain or continue. |
| fatal fault | block new work and expose first-fault state. |
| thermal/power model event | record status and optionally enter drain state. |
| debug pause | lifecycle-gated pause, visible in status. |

## Guardrails

- Do not add performance counters without defining reset and clear behavior.
- Do not optimize for peak bandwidth if TTFT or management latency regresses beyond budget.
- Do not claim power savings from clock gating without toggle or active-cycle evidence.
- Do not use benchmark naming without reporting workload conditions.

## Review Checklist

- Does each PPA decision trace to a workload or physical-flow issue?
- Are counters attributable to requester or traffic class where needed?
- Can a regression compare before/after values deterministically?
- Is throttling visible to software/debug?
- Does the management path remain observable during throttling?
