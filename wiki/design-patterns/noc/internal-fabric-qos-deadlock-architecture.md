---
title: Internal Fabric QoS and Deadlock Architecture
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets internal fabric
source_links:
  - "https://developer.arm.com/documentation/ihi0022/latest/"
  - "https://github.com/pulp-platform/axi"
  - "https://parallel.princeton.edu/openpiton/"
  - "local:/home/s8/Babel/wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/computer-architecture"
  - "area/rtl"
  - "concept/noc"
  - "concept/qos"
  - "status/design-relevant"
confidence: high
---

# Internal Fabric QoS and Deadlock Architecture

## Scope

This note covers the logic-die internal fabric, not HIPI D2D. Phase A should use a fixed AXI fabric rather than a generalized NoC. PULP AXI and OpenPiton are useful open-source references for disciplined interconnect design and manycore network concerns, but this project should remain a small, auditable fabric.

## Phase A Fabric Policy

| Policy | Rule |
|---|---|
| Topology | Fixed 2 masters x 3 slaves unless architecture gate reopens. |
| Routing | Address decode, no adaptive route. |
| Ordering | Per-ID ordered, no cross-ID aggressive reordering. |
| QoS | Static priority classes. |
| Outstanding | Small explicit limits. |
| Deadlock recovery | Timeout, fault log and drain/reset policy. |

## Priority Classes

| Priority | Traffic |
|---|---|
| P0 | reset, lifecycle, debug unlock, fatal alert, management status. |
| P1 | command queue, doorbell, completion, fault queue. |
| P2 | host model load and result readback. |
| P3 | GPGPU bulk DRAM read/write. |

P0/P1 traffic must remain inspectable under P3 saturation. If implementation shares the same AXI crossbar, this requires small buffers, bounded arbitration and timeout/fault paths.

## Deadlock Hazards

| Hazard | Mitigation |
|---|---|
| Circular wait between read response and write request buffers | Separate channel buffers or bounded arbitration proof. |
| GPGPU adapter source ID exhaustion | Scoreboard full backpressure and timeout visibility. |
| Management access starved by bulk memory | Priority arbitration and test. |
| Reset while outstanding transactions exist | Drain/cancel/poison policy. |
| Decode miss not completing | Deterministic DECERR/SLVERR response. |

## Required MAS Fields

```yaml
fabric:
  masters:
    gpgpu_mem_axi_m:
      outstanding_limit: 8
      qos_default: bulk
    hipi_host_axi_m:
      outstanding_limit: 4
      qos_default: control_or_load
  slaves:
    gpgpu_cmd_csr_s:
    dram_phase_a_axi_s:
    sys_csr_debug_s:
  arbitration:
    policy: static_priority_then_round_robin
  timeout:
    enabled: true
    visible_register: FABRIC_TIMEOUT_LOG
```

## Verification

- Saturate GPGPU memory and read management status.
- Fill adapter scoreboard and verify clean backpressure.
- Inject DECERR/SLVERR and verify completion/fault mapping.
- Reset during mixed read/write outstanding.
- Check that all valid requests eventually receive response or visible fault.

## Upgrade Rule

Do not introduce a mesh NoC, virtual-channel router or credit-based internal fabric until a measured bottleneck proves the fixed AXI fabric cannot meet target. If upgraded, preserve the same requester IDs, security attributes and fault semantics.

