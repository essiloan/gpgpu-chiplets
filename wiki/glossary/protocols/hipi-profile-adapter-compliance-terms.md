---
title: HIPI Profile Adapter and Compliance Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-phase-a-profile-and-traffic-class-contract.md"
  - "local:wiki/protocols/chiplet/hipi-paif-cpif-adapter-boundary-contract.md"
  - "local:wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md"
  - "local:wiki/protocols/verification/protocol-compliance-evidence-matrix.md"
  - "local:wiki/protocols/bus/tilelink-like-to-axi-reference-boundary.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/hipi"
  - "concept/protocol"
  - "concept/glossary"
confidence: high
---

# HIPI Profile Adapter and Compliance Terms

This glossary complements the AXI/valid-ready glossary with HIPI, protocol-profile and adapter-boundary vocabulary. HIPI project notes remain the authority for exact local meaning.

## Protocol Profile Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| HIPI | High-performance Interposer Interconnect | Project chiplet die-to-die protocol reference. | The only external chiplet protocol path in current local architecture. | UCIe, CXL, PCIe, CHI or BoW fallback. |
| protocol profile | local subset, profile | Selected subset and constraints of a broader protocol for a project phase. | Phase A HIPI profile states traffic classes, modeled behavior and exclusions. | Full standard compliance. |
| traffic class | TC, class of service | Protocol-level grouping for traffic with different priority/ordering/flow rules. | Used to separate command, data, management and debug/telemetry paths if defined locally. | AXI ID. |
| PAIF | protocol adaptation interface | HIPI-related adaptation boundary term in local protocol notes. | Used to describe mapping between HIPI-facing behavior and internal interfaces. | Physical pin interface. |
| CPIF | chiplet protocol interface | HIPI-related protocol-facing interface term in local notes. | Used for chiplet endpoint/interface partitioning. | AXI CSR interface. |
| adapter boundary | bridge boundary | Contract where one protocol or semantic domain maps into another. | HIPI-to-internal-fabric and TL-like-to-AXI boundaries require explicit mapping rules. | Register slice or timing cut. |
| TL-like | TileLink-like | Local/frozen-core interface resembling TileLink concepts without claiming TileLink compliance. | Used only for wrapper mapping around the GPGPU boundary. | CHIPS Alliance TileLink implementation. |
| ordering domain | ordering scope | Set of transactions whose ordering is constrained by a protocol or project rule. | Must be stated when mapping HIPI/TL-like/AXI behavior. | Clock domain. |
| completion | response completion | Event indicating a request has completed or produced its response. | Scoreboards and reset drain policy depend on completion semantics. | Interrupt completion event unless mapped. |
| retry | protocol retry | Reissue or replay behavior after a recoverable error or resource condition. | Use only if local HIPI profile defines retry behavior. | Software rerun of a failed test. |
| link lifecycle | reset/train/active/error | State model for link bring-up, active operation and error recovery. | Local HIPI lifecycle note defines what is modeled in Phase A. | Global chip reset sequence alone. |
| training | link training | Procedure establishing link readiness or alignment. | Must be stated as real, modeled, stubbed or out-of-scope in Phase A. | Protocol transaction acceptance. |
| management channel | sideband channel | Lower-bandwidth control/status/debug channel associated with a link. | Used for HIPI manageability/debug/security discussions. | Main data channel. |
| negative test | illegal stimulus | Verification case intentionally violating protocol or profile assumptions. | Required before strong protocol-compliance claims. | Random failing test. |
| compliance evidence | conformance evidence | Test/proof/report set supporting a protocol compliance or profile claim. | Local evidence matrix defines minimum Phase A claim language. | Glossary definition. |
| non-adopted protocol | excluded protocol | Protocol intentionally not used by the project architecture. | UCIe/CXL/PCIe/CHI/BoW terms may be reference vocabulary only. | Future approved design option. |
| UART profile | debug serial profile | Local serial debug-console protocol subset. | Used only where `wiki/protocols/serial` adopts UART-style behavior. | Chiplet D2D protocol. |

## Project Guardrails

- Do not replace HIPI with UCIe/CXL/PCIe/CHI/BoW in local design notes.
- "TL-like" must remain a local wrapper-boundary description unless exact TileLink compliance is proven.
- Protocol compliance claims require the evidence matrix, not just positive directed tests.
- Link lifecycle terms must distinguish modeled behavior from physical/link-layer implementation.

## Read Next

| question | local note |
|---|---|
| What is the local HIPI source? | `wiki/protocols/chiplet/hipi-protocol.md` |
| What is Phase A HIPI profile? | `wiki/protocols/chiplet/hipi-phase-a-profile-and-traffic-class-contract.md` |
| Where are PAIF/CPIF adapters defined? | `wiki/protocols/chiplet/hipi-paif-cpif-adapter-boundary-contract.md` |
| How is lifecycle/recovery scoped? | `wiki/protocols/chiplet/hipi-link-lifecycle-training-error-recovery-contract.md` |
| What evidence supports protocol claims? | `wiki/protocols/verification/protocol-compliance-evidence-matrix.md` |
