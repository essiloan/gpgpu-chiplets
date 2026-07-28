---
title: AXI4-Lite CSR Register Protocol Contract
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets CSR and control plane
source_links:
  - "local:wiki/protocols/bus/axi4-lite.md"
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:wiki/interfaces/register-map/csr-side-effect-atomicity-and-clear-semantics-contract.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/axi-lite"
  - "concept/register-map"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# AXI4-Lite CSR Register Protocol Contract

## Decision

AXI4-Lite is the project control-plane protocol for CSR, command doorbell, status, debug, lifecycle and error/fault registers. It is not a bulk data transport and must not inherit assumptions from full AXI4 burst traffic.

## Channel Rules

| channel | rule |
|---|---|
| AW | Address/control is accepted only on `AWVALID && AWREADY`; it may arrive before or after W. |
| W | Data/strobes are accepted only on `WVALID && WREADY`; WSTRB controls byte updates. |
| B | One write response is returned after the target has accepted both AW and W and applied or rejected the operation. |
| AR | Read address is accepted on `ARVALID && ARREADY`; no burst length exists. |
| R | One read response returns data and response status for the accepted AR. |

## CSR Side-Effect Policy

| CSR type | AXI4-Lite behavior |
|---|---|
| read-only status | Writes return SLVERR or are ignored only if explicitly documented. |
| write-one-to-clear | WSTRB must be honored; clear is applied only to written byte lanes. |
| doorbell | Write completion means the doorbell write was accepted by the register block, not necessarily that the GPGPU has started work. |
| command descriptor pointer | Descriptor memory visibility requires software ownership/fence protocol before doorbell. |
| fault queue pop/ack | Reads and writes must document whether they consume entries or only observe state. |
| debug/lifecycle controls | Access must be gated by lifecycle/security policy before state mutation. |

## Decode and Protection

Every AXI4-Lite access shall end in a deterministic response:

| condition | response |
|---|---|
| implemented address and legal access | OKAY |
| implemented address but illegal direction or write mask | SLVERR |
| unimplemented address in a decoded aperture | SLVERR plus local fault if configured |
| no slave selected | DECERR through default responder |
| privileged register from non-privileged requester | SLVERR plus security fault counter |

## Integration Rules

- Do not merge CSR and bulk memory regions behind an ambiguous slave.
- Do not place command queue payloads in side-effect registers; use memory descriptors plus doorbells.
- Do not assume AW and W are accepted in the same cycle.
- Do not create combinational dependencies from READY back to VALID across module boundaries.
- Do not use AXI4-Lite to model HIPI Flit transport; it is the local post-translation CSR protocol.

## MAS Fields

```yaml
axi4_lite_csr_profile:
  data_width_bits: 32
  addr_width_bits: 32
  strobe_granularity_bytes: 1
  default_decode_response: DECERR
  side_effect_rules:
    doorbell: write_accept_only
    w1c: byte_strobe_aware
    fault_ack: explicit_per_register
  requesters:
    - hipi_host_m_axil
    - mgmt_m_axil
```

## Verification

- Directed AW-before-W and W-before-AW tests.
- Random backpressure on all five channels.
- Byte-strobe tests for W1C and partial writes.
- Illegal write/read side-effect negative tests.
- Decode-miss and privileged-access-denied tests.
- Reset-during-transaction regression with no lost response.

