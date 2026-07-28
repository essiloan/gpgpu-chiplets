---
title: MAS Interface Schema and Handoff Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets MAS interface schema
source_links:
  - "local:designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:wiki/interfaces/source-digests/interfaces-enterprise-source-map-2026-07-09.md"
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "url:https://www.accellera.org/downloads/standards/ip-xact"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/mas"
  - "concept/interface-contract"
  - "concept/schema"
confidence: high
---

# MAS Interface Schema and Handoff Contract

## Decision

MAS must carry concrete interface contracts, not wildcard placeholders. RTL generation may start only after interface widths, clocks, resets, directions, register blocks and verification hooks are internally consistent with PRD and `arch_spec`.

## Required MAS Interface Fields

```yaml
interface:
  name:
  protocol:
  owner_module:
  peer_module:
  direction:
  clock:
  reset:
  signal_groups:
    - name:
      width:
      direction:
      reset_value:
  payload_schema:
  ordering_domain:
  flow_control:
  error_policy:
  security_domain:
  verification_hooks:
```

## Handoff Gates

| gate | required evidence |
|---|---|
| no wildcard widths | no `TBD`, `*`, unconstrained placeholder in RTL-bound MAS |
| clock/reset complete | every interface references declared clock and reset |
| register source linked | CSR fields link to SystemRDL/YAML/HJSON source |
| error path declared | decode miss, timeout and permission denied behavior present |
| verification hooks | directed tests/assertions/scoreboards listed |
| banned features absent | no CXL/UCIe/PCIe fallback, no full IOMMU, no coherent host memory |

## Interface Package Set

At minimum, MAS should define:

- `hipi_host_m_axi` and/or `hipi_host_m_axil`;
- `gpgpu_mem_m_axi`;
- `dram_s_axi`;
- `csr_s_axil`;
- command descriptor and doorbell registers;
- completion/fault/event register interfaces;
- debug/DFx/telemetry access paths;
- clock/reset domains and CDC crossings.

## Review Questions

1. Can an RTL engineer instantiate ports without opening prose-only notes?
2. Can a verification engineer bind protocol and side-effect checks from MAS?
3. Can generated headers and RAL match the same register source?
4. Can a fault be traced from interface response to fault record?
5. Does every external-source-inspired feature remain inside project scope?

