---
title: Protocol Compliance Evidence Matrix
type: verification-note
status: reviewed
scope: Babel/cadence_harness protocol evidence gates
source_links:
  - "local:wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
  - "local:wiki/protocols/bus/axi-protocol-checker-coverage-and-negative-tests.md"
  - "local:wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/verification-ip.html"
  - "url:https://www.synopsys.com/verification/verification-ip.html"
  - "url:https://eda.sw.siemens.com/en-US/ic/questa/simulation/verification-ip/"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [verification, architecture, mas, rtl]
topic_tags: [area/verification, concept/protocol, concept/evidence-gate, status/design-relevant]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Protocol Compliance Evidence Matrix

## Rule

Protocol documentation is not compliance evidence by itself. Compliance or conformance language requires a named profile, a checker/assertion/test plan, execution artifacts and a list of unsupported features.

## Evidence Matrix

| protocol | local claim allowed after docs only | evidence required for stronger claim |
|---|---|---|
| AXI4 | "Uses a constrained AXI4 local profile." | Protocol checker or SVA run, positive/negative coverage, waveform/log pointers. |
| AXI4-Lite | "Uses AXI4-Lite-style CSR access." | Five-channel checker, AW/W independence tests, side-effect register tests. |
| HIPI | "Implements/models a project HIPI Phase A profile." | Authorized standard review, profile configuration, packet/Flit/link tests, error-recovery evidence. |
| DRAM AXI VIP | "Uses behavioral AXI memory model." | VIP wrapper tests; no HBM compliance claim. |
| UART | "Uses optional 16550-style debug UART." | Register/FIFO/baud/framing tests; lifecycle gating tests. |
| Non-adopted protocols | "Reference only." | No implementation evidence required; architecture gate confirms absent paths. |

## Artifact Checklist

| artifact | owner | required before ready-for-RTL |
|---|---|---|
| protocol profile table | architecture/MAS | yes |
| unsupported feature list | architecture/MAS | yes |
| assertion/checker binding list | verification | yes for generated RTL |
| directed negative tests | verification | yes for AXI/HIPI/CSR |
| coverage summary | verification | before signoff-style claim |
| source registry links | knowledge base | yes |

## Banned Claim Patterns

- "AXI-compliant" without a checker/profile evidence bundle.
- "HIPI-compliant" without standard-clause review and profile evidence.
- "HBM-compatible" when only DRAM_AXI_VIP was simulated.
- "CXL-like" as a substitute for non-coherent ownership documentation.
- "Debug secure" without lifecycle-gated negative tests.

## Minimal Phase A Gate

```yaml
protocol_evidence_gate:
  axi4_profile_named: true
  axil_csr_profile_named: true
  hipi_phase_a_profile_named: true
  non_adopted_protocols_absent: true
  non_coherent_memory_protocol_named: true
  unsupported_features_listed: true
  checker_plan_exists: true
```

