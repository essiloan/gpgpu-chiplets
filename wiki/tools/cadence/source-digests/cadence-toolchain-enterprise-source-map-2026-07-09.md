---
title: Cadence Toolchain Enterprise Source Map 2026-07-09
type: design-note
status: reviewed
scope: Babel/cadence_harness wiki/tools/cadence source governance
source_links:
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/.claude/references/cadence_flow_overview.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/conformal-technologies.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
source_quality: mixed-primary-and-official-vendor
last_verified: 2026-07-09
flow_stages: [tools, cadence, source-governance]
topic_tags: [area/eda-tools, area/digital-ic-design, concept/provenance, concept/cadence]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Toolchain Enterprise Source Map 2026-07-09

## Purpose

This note defines which sources may be used to make claims inside `wiki/tools/cadence`. It is a claim-control map, not a generic Cadence product overview.

The local harness rule is:

```text
Chiplet_Server live inventory and bb-* skill contracts are the executable truth.
Cadence official pages establish product role and intended domain.
Standards and format specifications establish artifact semantics.
Community or training material may explain usage patterns, but cannot override local runnable facts.
```

## Source Authority Layers

| layer | source family | allowed claims | disallowed claims |
|---|---|---|---|
| L0 | `Chiplet_Server` live probes in `.claude/references/chiplet_server_cadence_inventory.md` | Installed binaries, executable names, version strings, missing tools, wrapper requirements, observed command signatures. | General Cadence product capability beyond what was probed. |
| L1 | `.claude/skills/bb-invoke-*` and `.claude/skills/bb-check-*` | Harness input arguments, output JSON contract, render-run-parse steps, failure sentinels, local fallback behavior. | Vendor-wide command syntax not encoded or tested by the harness. |
| L2 | Cadence official product pages and datasheets | Tool role: synthesis, implementation, simulation, formal, LEC, timing, power integrity, extraction, physical verification. | Local availability, license status, command-line exactness on this server. |
| L3 | IEEE, Accellera, Si2, Synopsys or other format owners | Standard artifact meaning: SystemVerilog, UPF, SDC-like constraints, Liberty, LEF/DEF, SPEF, SDF, UCIS. | Cadence implementation-specific behavior unless also checked locally. |
| L4 | Open-source tools and community docs | Cross-check mental model for STA, extraction, synthesis and verification concepts. | Signoff equivalence to Cadence or foundry flows. |

## Cadence Tool Role Map

| harness tool page | official role source | local executable truth | wiki claim boundary |
|---|---|---|---|
| Genus | Cadence Genus Synthesis Solution | `bb-invoke-genus`, Genus 25.12 on `Chiplet_Server` | RTL to mapped ASAP7 gate netlist, SDF and QoR; PLE and multi-VT are local contract details. |
| Innovus | Cadence Innovus Implementation System | `bb-invoke-innovus`, Innovus 25.12 wrapper | Floorplan, place, CTS, route, extraction, streamOut and in-flow reports through the local Tcl renderer. |
| Xcelium | Cadence Xcelium Logic Simulator | `bb-invoke-xcelium`, xrun 26.03 | RTL/gate simulation, coverage database generation and log parsing. |
| Conformal | Cadence Conformal Technologies | `bb-invoke-conformal`, `lec` 25.20 | Logic equivalence, not physical LVS. |
| JasperGold | Cadence Jasper Formal Verification Platform | `bb-invoke-jaspergold`, Jasper 2026.03 | Formal property, CDC/RDC and formal lint use cases. |
| Tempus | Cadence Tempus Timing Signoff Solution | standalone `tempus` not found; `bb-invoke-tempus` uses Innovus timing by default | Standalone Tempus is an upgrade path; current timing evidence is Innovus integrated timing. |
| Quantus | Cadence Quantus Extraction Solution | direct `quantus` not used; QRC via Innovus `extractRC` | SPEF generation through Innovus wrapper is current truth. |
| Voltus | Cadence Voltus IC Power Integrity Solution | standalone `voltus` not found; `bb-invoke-voltus` uses Innovus rail-analysis | Power/IR evidence is Innovus rail-analysis; standalone Voltus is an upgrade path. |
| Pegasus / PhysVerify | Cadence Pegasus Verification System | standalone Pegasus not found; `bb-invoke-physverify` defaults to Innovus verify commands | In-flow DRC/connectivity only; not foundry signoff DRC/LVS. |
| IMC / coverage | Cadence Xcelium coverage ecosystem and vManager/coverage context | `imc` not found; Xcelium `cov_work/` can be generated | Coverage collection must fail closed until IMC or alternative parser exists. |

## Artifact Standards to Cite

| artifact | primary meaning source | harness usage |
|---|---|---|
| SystemVerilog | IEEE 1800 | RTL, testbench, assertions and gate-level netlist language boundary. |
| SDC | tool SDC manuals and local `bb-create-sdc` contract | Timing constraints generated from MAS, validated with Genus or future Tempus. |
| Liberty `.lib` | Liberty format ownership and PDK collateral | Cell timing, power and area models for Genus/Innovus/STA. |
| LEF/DEF | Si2 LEF/DEF references and ASAP7 collateral | Physical abstract and routed design exchange. |
| SPEF | IEEE/SPEF ecosystem and QRC collateral | Parasitic exchange from Quantus/Innovus to STA/rail analysis. |
| SDF | IEEE 1497 | Gate timing annotation for Xcelium gate simulation. |
| GDSII/OASIS | streamOut maps and foundry/PV ecosystem | Layout streamout artifact; in this harness it is a research-flow deliverable. |
| UCIS-like coverage data | Accellera UCIS context and Cadence coverage tools | Coverage database concept; current server lacks IMC parser. |

## Claim Rules

- A page may say "Cadence positions Tempus as signoff STA" only with a Cadence official source.
- A page may say "this harness runs STA through Innovus timing" only with local skill and inventory sources.
- A page must not say "Voltus signoff is available" unless a future live probe finds standalone `voltus` or the wrapper is updated.
- A page must not equate Innovus `verify_drc`/`verifyConnectivity` with Pegasus/Calibre/foundry physical signoff.
- A page must preserve the gpgpu_chiplets architecture guardrails: frozen GPGPU/DRAM cores, HIPI-only external path, wrapper-only changes, and ASAP7 no-tapeout target.

## Retrieval Gaps

- Public Cadence pages are authoritative for product positioning, but detailed command references are often gated behind Cadence Support and were not copied into the wiki.
- No full Cadence run was executed in this documentation pass.
- The live inventory is dated 2026-07-07 and should be re-probed before changing executable claims.

