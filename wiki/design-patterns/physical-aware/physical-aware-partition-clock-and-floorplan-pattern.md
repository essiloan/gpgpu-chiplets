---
title: Physical-Aware Partition Clock and Floorplan Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets physical-aware architecture
source_links:
  - "local:wiki/physical-design/signoff-checklists/architecture-to-physical-handoff-checklist.md"
  - "local:wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md"
  - "local:wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md"
  - "url:https://github.com/The-OpenROAD-Project/asap7"
  - "url:https://openroad.readthedocs.io/en/latest/main/README.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "synthesis"
  - "physical-design"
  - "sta"
  - "signoff"
topic_tags:
  - "area/physical-design"
  - "area/eda-tools"
  - "area/digital-ic-design"
  - "concept/floorplan"
  - "concept/clocking"
confidence: high
---

# Physical-Aware Partition Clock and Floorplan Pattern

## Purpose

This pattern pulls physical implications into architecture review before RTL grows. It does not replace the physical handoff checklist; it adds early partition questions for wrapper, fabric, memory and management logic.

## Physical-Aware Views

| view | architecture decision affected |
|---|---|
| hierarchy | which blocks become synthesis/place groups or wrappers |
| bus width | AXI data width, register slicing and congestion |
| clocking | number of clocks, generated clocks and CDC/RDC scope |
| reset | reset fanout, release sequencing and physical control points |
| SRAM/macro | memory wrapper placement and route channels |
| management island | always-visible debug/status access under data-path congestion |
| package edge | HIPI/DRAM interface orientation and pin/bump planning |

## Early Constraints Template

```yaml
physical_architecture:
  hierarchy:
    top:
    major_partitions: [gpgpu_wrapper, axi_fabric, dram_wrapper, csr_mgmt, hipi_endpoint]
  clocks:
    - name: clk_sys
      target_mhz:
      generated: false
  reset_domains:
    - name: rst_sys_n
      release_policy: async_assert_sync_release
  wide_buses:
    - name: gpgpu_dram_axi
      width_bits: 1024
      pipeline_cut_policy: required_near_boundary
  floorplan_hints:
    gpgpu_wrapper:
    dram_wrapper:
    management_csr:
```

## Review Rules

- A wide bus must have a register-slice or placement rationale.
- A new clock must carry CDC/RDC and SDC implications before RTL is accepted.
- A reset tree must identify reset source, synchronizer and release dependency.
- Management/status paths should not be physically buried behind bulk data logic.
- ASAP7/open PDK feasibility is not a production signoff claim.

## Verification and Flow Hooks

| artifact | purpose |
|---|---|
| hierarchy manifest | shows which modules physical flow should preserve or group |
| clock/reset inventory | feeds SDC, CDC/RDC and reset tests |
| wide-bus register-slice plan | reduces late timing closure surprises |
| management path latency budget | verifies status access under backpressure |
| physical handoff checklist | bridges architecture to Cadence/ASAP7 reports |

## Read Next

| topic | local note |
|---|---|
| physical handoff | `wiki/physical-design/signoff-checklists/architecture-to-physical-handoff-checklist.md` |
| ASAP7/Cadence flow | `wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md` |
| clock/reset architecture | `wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md` |
| register pipeline cuts | `wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md` |
