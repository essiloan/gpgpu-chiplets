---
title: Address Map Requester and Security Domain Architecture
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets address security domains
source_links:
  - "https://docs.kernel.org/core-api/dma-api-howto.html"
  - "https://csrc.nist.gov/publications/detail/sp/800-160/vol-1-rev-1/final"
  - "local:/home/s8/Babel/wiki/design-patterns/dma/non-coherent-dma-memory-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags: [area/chiplet, area/digital-ic-design, concept/address-map, concept/security-domain]
confidence: high
---

# Address Map Requester and Security Domain Architecture

## Decision

The architecture shall explicitly separate address regions, requester IDs and security domains. Phase A uses static apertures and default-deny firewall policy, not a full IOMMU.

## Address Regions

| Region | Purpose | Access |
|---|---|---|
| `DRAM_WEIGHT` | model weights | host write before launch, GPGPU read. |
| `DRAM_KV` | KV cache | GPGPU read/write, host debug read. |
| `DRAM_ACT` | activations/workspace | GPGPU read/write. |
| `DRAM_RESULT` | output buffer | GPGPU write, host read after completion. |
| `GPGPU_CSR` | command/status | host/control, adapter. |
| `SYS_CSR` | boot, lifecycle, RAS, debug | management/debug. |
| `DEBUG_TRACE` | trace/debug buffer | lifecycle-gated. |
| `RESERVED` | holes/guard | no access; deterministic fault. |

## Requester IDs

```yaml
requesters:
  host_hipi_m:
    trust: external_privileged_or_test
    allowed_regions: [GPGPU_CSR, SYS_CSR, DRAM_WEIGHT, DRAM_RESULT]
  gpgpu_mem_m:
    trust: device_compute
    allowed_regions: [DRAM_WEIGHT, DRAM_KV, DRAM_ACT, DRAM_RESULT]
  local_controller:
    trust: local_privileged
    allowed_regions: [SYS_CSR, GPGPU_CSR]
  debug_agent:
    trust: lifecycle_gated
    allowed_regions: [SYS_CSR, DEBUG_TRACE, selected_dram]
```

## Security Attributes

Each transaction should map to:

- requester ID;
- privilege/debug/lifecycle domain;
- read/write/execute-like permission where meaningful;
- ordering domain;
- QoS class;
- fault attribution code.

## Firewall Rules

- Default deny after reset.
- Reserved holes return deterministic error response and fault code.
- Aperture writes require privileged host or local controller.
- Debug access depends on lifecycle state.
- Region lock after model load is optional but recommended for weight integrity tests.

## Generated Sources

The following should derive from one address/register source:

```text
address_map.yaml
requester_id_map.yaml
security_domain_map.yaml
error_code.yaml
system_registers.rdl
```

## Verification

1. Each requester accesses allowed region successfully.
2. Each requester is denied at least one forbidden region.
3. Decode holes produce deterministic fault.
4. Locked lifecycle blocks debug trace access.
5. Fault log records requester and region.

