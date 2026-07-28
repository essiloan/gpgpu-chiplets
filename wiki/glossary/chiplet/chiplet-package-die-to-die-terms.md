---
title: Chiplet Package and Die-to-Die Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/glossary/source-digests/glossary-authoritative-source-map-2026-07-09.md"
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md"
  - "local:wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md"
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://standards.ieee.org/ieee/1838/5073/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/die-to-die-interconnect"
  - "concept/package"
  - "concept/glossary"
confidence: high
---

# Chiplet Package and Die-to-Die Terms

This glossary normalizes multi-die vocabulary for `gpgpu_chiplets`. UCIe and IEEE 1838 are used as public reference vocabularies, but the local project remains HIPI-based unless a design note states otherwise.

## Core Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| chiplet | die, tile | A separately designed die intended to be integrated with other dies in one package or system-in-package. | The project models a compute-side GPGPU chiplet and a DRAM-side/VIP-facing memory boundary. | An RTL module. A chiplet has package, test, power and lifecycle implications. |
| System-in-Package | SiP, multi-die package | A packaged product containing multiple dies or chiplets with package-level integration. | Architecture notes use SiP terminology to discuss boot, DFx, debug, telemetry and package-level fault containment. | SoC. A monolithic SoC may not have die-to-die bring-up or package test boundaries. |
| die-to-die link | D2D, chiplet link | Interconnect crossing a die boundary inside a package. | HIPI is the project die-to-die protocol reference. AXI remains internal fabric vocabulary. | Board-level serial link or ordinary on-chip bus. |
| package substrate | interposer, bridge, organic substrate | Physical package fabric that carries signals and power between dies. | Phase A mainly documents logical and wrapper contracts; package terms are used for future physical planning. | On-chip NoC routing. Package routing has different SI, PI and test issues. |
| bump map | micro-bump map, C4 map | Ordered package-pin or die-bump assignment for D2D interfaces and power delivery. | Glossary term for future HIPI physical binding and package checklist. | RTL port list. A port list lacks pitch, orientation and assembly context. |
| sideband channel | sideband, management channel | Lower-bandwidth channel for management, debug, training, status or control traffic. | Useful reference for HIPI bring-up/debug planning and RAS/telemetry partitioning. | Main data path. Sideband must not silently carry high-bandwidth payload traffic. |
| link training | bring-up, initialization | Procedure that prepares a physical or logical link for reliable operation. | Local docs should state what is stubbed, modeled or verified for HIPI in Phase A. | Reset release. Reset release is necessary but not equivalent to link training. |
| lane | D2D lane, physical lane | A repeated physical data path in a multi-lane interconnect. | Only use for physical/package planning if the HIPI source defines lanes. | AXI channel. AXI channels are logical protocol paths. |
| flit | flow-control unit | Fixed or structured transfer unit used by some interconnect protocols. | Use only if the local protocol note defines HIPI transfer units this way. | AXI beat or packet in unrelated protocols. |
| adapter | bridge, protocol wrapper | Logic that maps one interface or protocol contract to another. | GPGPU wrapper and TL-like-to-AXI adapter notes are local architecture contracts. | Retiming register. An adapter may alter transactions; a register slice should not. |
| protocol stack | PHY/link/transaction layers | Layered view of an interconnect. | Use to keep HIPI physical, link and transaction concerns separated from AXI fabric concerns. | A single RTL file or module hierarchy. |
| compliance test | conformance test | Test suite intended to show a design follows a standard or profile. | Local Phase A can run project checks; do not call them UCIe compliance or IEEE compliance unless the exact suite is used. | Directed smoke test. |
| die wrapper | test wrapper, 1838 wrapper | Test access boundary around a die in a multi-die product. | Referenced by the multi-die DFT checklist for future test planning. | Functional wrapper. Test wrappers serve manufacturing/test access. |
| known good die | KGD | Die characterized as acceptable before assembly. | Useful manufacturing term for enterprise architecture risk tracking. | RTL regression pass. Regression pass is not silicon screening. |
| DFx | DFT, DFD, DFM, DFR | Design-for-test/debug/manufacturing/reliability umbrella. | UCIe public material and local RAS/debug notes motivate treating debug, telemetry and test as architecture concerns. | Verification only. DFx crosses architecture, RTL, physical and manufacturing. |

## Project Reading Path

| question | read next |
|---|---|
| What is the actual local D2D protocol? | `wiki/protocols/chiplet/hipi-protocol.md` |
| How is package/test planning scoped? | `wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md` |
| Where do boot and DFx concepts enter architecture? | `wiki/design-patterns/chiplet/chiplet-boot-lifecycle-security-contract.md` |
| How should address/security domains cross chiplet boundaries? | `wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md` |

## Project-Specific Guardrails

- Do not replace HIPI terminology with UCIe terminology in design contracts.
- Do not claim multi-die DFT compliance without an explicit die-wrapper, test-access and package-test plan.
- Keep package/power/test constraints visible even when Phase A uses behavioral or VIP models.
- Treat "chiplet" as a system boundary term, not a convenient synonym for a submodule.
