---
title: DRAM VIP Bank Wrapper AXI Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets DRAM VIP wrapper
source_links:
  - "local:wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md"
  - "local:wiki/interfaces/bus/axi4-axi4-lite-profile-and-port-map-contract.md"
  - "local:designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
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
  - "area/chiplet"
  - "area/rtl"
  - "concept/dram"
  - "concept/axi"
  - "concept/interface-contract"
confidence: high
---

# DRAM VIP Bank Wrapper AXI Interface Contract

## Decision

The Phase A DRAM target is a wrapper around the existing `DRAM_AXI_VIP` behavior. The wrapper may add bank decode, aperture checks, counters and response/error handling, but it shall not silently change the VIP core protocol semantics or capacity assumptions.

## Wrapper Responsibilities

| function | rule |
|---|---|
| bank decode | map address ranges to one or more unmodified VIP banks |
| width adaptation | explicit and reviewed if fabric width differs from VIP width |
| response mapping | preserve AXI response semantics into local fault taxonomy |
| counters | count reads, writes, stalls, decode misses and poison/fault events |
| init/ready | expose DRAM ready/state to boot and command gating |
| reset | define outstanding behavior before releasing next command |

## Bank Map Contract

```yaml
dram_bank_wrapper:
  capacity_model:
    requested_bytes:
    implemented_bytes:
    bank_count:
    bank_size_bytes:
  axi_slave:
    addr_width:
    data_width:
    id_width:
    max_burst_len:
  regions:
    - name: DRAM_WEIGHT
      base:
      size:
      bank_policy: static_decode
    - name: DRAM_KV
      base:
      size:
      bank_policy: static_decode
```

## Interface Rules

- A request outside implemented capacity returns a deterministic error and fault record.
- A bank conflict may apply backpressure but must not corrupt ordering.
- Width adaptation must preserve byte strobes and error propagation.
- VIP latency model values are not product timing promises.
- 3D stacked DRAM / TSV planning remains a system contract, not proof of Phase A VIP implementation.

## Verification Hooks

| scenario | expected result |
|---|---|
| in-range read/write | data returns through AXI response path |
| out-of-range access | DECERR/SLVERR policy and fault log |
| bank boundary burst | accepted only if profile supports it; otherwise deterministic error |
| masked write | byte enables preserved |
| reset with outstanding | no stale response corrupts later command |

