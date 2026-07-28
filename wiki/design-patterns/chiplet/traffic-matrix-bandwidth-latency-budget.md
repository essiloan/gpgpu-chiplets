---
title: Traffic Matrix Bandwidth and Latency Budget for GPGPU Chiplet
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets traffic architecture
source_links:
  - "https://crd.lbl.gov/departments/computer-science/par/research/roofline/"
  - "https://developer.arm.com/documentation/ihi0022/latest/"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/chiplet, area/computer-architecture, concept/traffic-matrix, concept/performance-model]
confidence: high
---

# Traffic Matrix Bandwidth and Latency Budget for GPGPU Chiplet

## Decision

The architecture shall maintain a traffic matrix before expanding modules. Traffic drives AXI fabric size, DRAM wrapper depth, HIPI VC allocation, counters, verification and physical routing risk.

## Traffic Classes

| Class | Source | Target | Criticality | Phase A handling |
|---|---|---|---|---|
| Command/control | Host via HIPI | GPGPU command CSR | Latency sensitive | Small CSR/doorbell path. |
| Model load | Host via HIPI | DRAM window | Bandwidth burst | HIPI write to AXI/DRAM. |
| GPGPU memory read | GPGPU adapter | DRAM wrapper | Throughput critical | 1024-bit AXI path. |
| GPGPU memory write | GPGPU adapter | DRAM wrapper | Throughput critical | 1024-bit strobed writes. |
| Completion/fault | GPGPU/RAS | Host/debug | Latency/debug critical | Polling-first plus fault log. |
| Management/security | local controller | all blocks | Must progress | Priority over bulk traffic. |
| Debug/trace | debug agent | CSR/DRAM | Diagnostic | lifecycle-gated, bounded. |

## Matrix Template

```yaml
traffic_matrix:
  - id: TM-GPU-DRAM-RD
    source: gpgpu_mem_axi_m
    target: dram_phase_a_axi_s
    direction: read
    data_width_bits: 1024
    sustained_gbs:
    peak_gbs:
    max_outstanding:
    burst_bytes:
    ordering_domain: per_source_id
    qos_class: bulk
    timeout_cycles:
    counters: [read_beats, read_latency_histogram, backpressure_cycles]
    tests: [random_burst, backpressure, reset_during_outstanding]
```

## Latency Budget

Every latency-sensitive path should be decomposed:

```text
host command -> HIPI endpoint -> AXI fabric -> CSR adapter -> GPU host_req
GPGPU request -> adapter scoreboard -> AXI fabric -> DRAM wrapper -> response path
fault event -> first-fault log -> host/debug read -> software action
```

For each segment record:

- minimum and maximum expected cycles;
- queue depth and backpressure source;
- timeout policy;
- error response;
- counter or trace point.

## Architectural Rules

- Management/security/debug traffic must not depend on saturated bulk memory traffic.
- Bulk traffic should have explicit throughput targets and measured efficiency.
- QoS should start static and small; dynamic QoS requires bottleneck evidence.
- Timeout values must be long enough for legal backpressure but finite enough to recover from hangs.
- A missing traffic entry is a design bug if a module communicates in RTL.

## Verification

- One directed test per traffic class.
- At least one saturation test with management read progress.
- Backpressure on each AXI channel.
- Fault injection for timeout, decode miss and poisoned response.
- Counter correlation between traffic generator, fabric and endpoint.

