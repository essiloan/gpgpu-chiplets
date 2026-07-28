---
title: AXI Width ID and Response Mapping Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets AXI mapping
source_links:
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "local:wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md"
  - "local:wiki/design-patterns/noc/axi-fabric-ordering-qos-and-backpressure-pattern.md"
  - "url:https://developer.arm.com/documentation/ihi0022/hc"
  - "url:https://github.com/pulp-platform/axi"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/axi, concept/error-response]
confidence: high
---

# AXI Width ID and Response Mapping Contract

## Decision

Width conversion, ID mapping and response mapping shall be explicit interface contracts, not implicit adapter behavior. The frozen GPGPU TL-like memory side has 1024-bit data and source-ID semantics; the AXI adapter must preserve observable ordering and errors.

## Width Policy

| boundary | Phase A rule | consequence |
|---|---|---|
| GPGPU raw memory beat | preserve 1024-bit payload where feasible | avoids early semantic loss |
| AXI fabric data width | declare in MAS before RTL | all adapters derive from one profile |
| byte enables/strobes | preserve mask/`WSTRB` equivalence | masked write tests required |
| narrow transfers | reject or adapt by reviewed rule | no silent truncation |
| multibeat split | allowed only with sequence scoreboard | error on any beat poisons the whole transaction |

## ID Mapping

```yaml
id_mapping:
  input:
    source_field: gpgpu_source_id
    width: 16
  output:
    axi_id_width:
    context_ram_entries:
  rule:
    - allocate context before issuing AXI address
    - preserve requester and sequence metadata until final response
    - release context only on B or final R beat
    - reject or stall when context RAM is full
```

## Response Mapping

| AXI response | local action |
|---|---|
| `OKAY` | complete request normally |
| `EXOKAY` | unsupported unless exclusive access is explicitly enabled |
| `SLVERR` | mark target fault, poison response to GPGPU wrapper and log first fault |
| `DECERR` | mark decode/security aperture fault and log requester/region |

If a multibeat read receives a failing response on any beat, the wrapper shall not expose a partial success to host-visible completion. It must record enough detail to debug the failing address/ID.

## Required Adapter Evidence

- static width assertions for data, strobe, ID and address fields;
- response scoreboard entries with ID, source, address region and operation;
- error injection tests for DECERR and SLVERR;
- no-credit and credit-full tests;
- reset-during-outstanding drain/cancel/poison policy.

## Open Questions

- Final AXI fabric data width if not 1024 bits.
- Whether DRAM VIP wrapper accepts the full Phase A GPGPU beat width or requires a reviewed width adapter.
- Whether host memory load/readback should share the wide data path or use a narrower host path.

