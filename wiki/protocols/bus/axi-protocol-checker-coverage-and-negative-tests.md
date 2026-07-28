---
title: AXI Protocol Checker Coverage and Negative Tests
type: protocol-note
status: reviewed
scope: Babel/cadence_harness AXI verification
source_links:
  - "local:wiki/protocols/bus/axi4-transaction-profile-ordering-burst-contract.md"
  - "local:wiki/protocols/bus/axi4-lite-csr-register-protocol-contract.md"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/verification-ip.html"
  - "url:https://www.synopsys.com/verification/verification-ip.html"
  - "url:https://eda.sw.siemens.com/en-US/ic/questa/simulation/verification-ip/"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [verification, rtl, mas]
topic_tags:
  - "area/verification"
  - "area/rtl"
  - "concept/axi"
  - "concept/protocol-checker"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# AXI Protocol Checker Coverage and Negative Tests

## Purpose

AXI compliance for this harness means two separate things:

1. The local AXI bundles obey the selected AMBA AXI4/AXI4-Lite protocol subset.
2. The local design rejects or reports transactions outside that subset deterministically.

No document should claim "AXI-compliant" unless the protocol checker evidence, local profile and negative tests are all named.

## Checker Placement

| interface | checker intent |
|---|---|
| `gpgpu_mem_m_axi` | Verify adapter-generated AXI from frozen GPGPU-side requests. |
| `hipi_host_m_axi` | Verify HIPI-ingress memory transactions after packet translation. |
| `dram_phase_a_s_axi` | Verify target-facing burst and response behavior. |
| `csr_s_axil` | Verify AXI4-Lite CSR single-beat and side-effect sequencing. |
| default error responder | Verify decode miss completes without hanging the fabric. |

## Positive Coverage

| coverage point | evidence |
|---|---|
| aligned read burst | address, length, size, RLAST and RRESP coverage. |
| aligned write burst | AW/W/B, WSTRB and WLAST coverage. |
| random backpressure | channel-level stall coverage. |
| per-ID ordering | scoreboard coverage by ID. |
| AXI4-Lite AW/W independence | AW-before-W and W-before-AW bins. |
| management under data saturation | CSR read/write completion while bulk traffic is active. |

## Negative Tests

| negative case | required behavior |
|---|---|
| decode miss | DECERR and fault counter. |
| unsupported exclusive/atomic | error before architectural state mutation. |
| unaligned or illegal narrow transfer | SLVERR or wrapper fault according to profile. |
| missing or early WLAST/RLAST | assertion failure in verification; not a silent pass. |
| WSTRB outside legal byte lanes | SLVERR and coverage hit. |
| reset during outstanding | drain/cancel/poison policy observed. |
| timeout | visible timeout counter and error response. |

## Artifact Checklist

- AXI profile YAML or MAS fields.
- Bound assertion/checker list.
- Test names and seeds for positive and negative coverage.
- Waveform or log pointer for one representative failure injection.
- Coverage summary with unhit bins explained.
- Statement of unsupported features, especially coherency, atomics and exclusives.

