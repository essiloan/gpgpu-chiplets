---
title: STA Power PDN DFT and Package Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md"
  - "local:wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md"
  - "local:wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md"
  - "url:https://openroad.readthedocs.io/en/latest/main/src/sta/README.html"
  - "url:https://openroad.readthedocs.io/en/latest/main/README.html"
  - "url:https://github.com/The-OpenROAD-Project/asap7"
  - "url:https://standards.ieee.org/ieee/1838/5073/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "physical-design"
  - "sta"
  - "power"
  - "signoff"
topic_tags:
  - "area/physical-design"
  - "area/eda-tools"
  - "concept/sta"
  - "concept/pdn"
  - "concept/dft"
  - "concept/glossary"
confidence: high
---

# STA Power PDN DFT and Package Terms

This glossary aligns physical-design and signoff vocabulary for the Cadence/ASAP7 harness. OpenROAD/OpenSTA and ASAP7 public docs provide open reference vocabulary; local Cadence reports remain the project evidence.

## Physical and Signoff Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| STA | static timing analysis | Graph-based timing check using netlist, libraries, constraints and parasitics. | Harness signoff vocabulary for setup/hold and path analysis. | Dynamic simulation. |
| SDC | Synopsys Design Constraints | Constraint format for clocks, IO delays, exceptions and timing intent. | Must match local clocks, generated clocks and false/multicycle paths. | RTL parameter file. |
| Liberty | `.lib` | Timing/power library model for standard cells/macros. | Required input for STA and synthesis. | LEF technology/abstract geometry. |
| SPEF | parasitic exchange format | Interconnect resistance/capacitance parasitic data. | Used for post-route timing accuracy. | SDF delay annotation. |
| SDF | standard delay format | Delay annotation for timing simulation. | Optional timing sim artifact, not the same as STA database. | SPEF. |
| setup check | max timing | Requirement that data arrives before capturing clock edge with margin. | Setup violations drive frequency/path optimization. | Hold check. |
| hold check | min timing | Requirement that data remains stable after capturing clock edge. | Hold fixing can add delay and affect area/power. | Setup check. |
| slack | timing margin | Difference between required and actual timing. | Negative slack requires review; positive slack is margin. | Clock period. |
| MCMM | multi-corner multi-mode | Timing analysis across multiple process, voltage, temperature corners and modes. | Use for enterprise-level signoff planning even if Phase A uses reduced views. | Single typical-corner smoke check. |
| CTS | clock tree synthesis | Physical construction of clock distribution network. | Affects skew, latency, power and timing closure. | RTL clock gating. |
| PDN | power delivery network | Power/ground distribution network across chip/package. | Important for chiplet/package planning and IR-drop context. | Power management firmware. |
| IR drop | voltage drop | Supply voltage loss due to current through resistance. | Physical signoff risk; not resolved by functional RTL tests. | Logic zero. |
| EM | electromigration | Reliability issue from current density over time. | Signoff/reliability concern for power and signal routes. | ESD. |
| DRC | design rule check | Layout geometry rule checking. | Required physical validity evidence. | Lint. |
| LVS | layout versus schematic | Check that layout connectivity matches schematic/netlist. | Required for implementation validity. | Formal equivalence. |
| DFT | design for test | Structures and policies enabling manufacturing test. | Multi-die DFT and scan/test controls must be architected. | DV testbench. |
| scan | scan chain | Test structure connecting sequential elements for controllability/observability. | Affects reset, clock gate test enable and DFT constraints. | Debug JTAG alone. |
| die wrapper | IEEE 1838 wrapper | Test access mechanism around dies in a stacked/multi-die context. | Future planning term in multi-die checklist. | Functional AXI wrapper. |
| ASAP7 | predictive 7nm PDK | Open predictive process/design kit used in local flow context. | Local harness uses ASAP7-like assets; cite local PDK inventory for actual available files. | Foundry production PDK. |

## Project Guardrails

- Do not call a result signoff-clean unless the exact checks and corners are listed.
- Do not use OpenROAD/OpenSTA documentation as evidence that a Cadence run passed. Use local Cadence reports.
- Do not treat ASAP7 as a production foundry PDK.
- Physical terms should include the artifact: netlist, SDC, Liberty, LEF/DEF, SPEF, GDS, reports or waiver.

## Read Next

| topic | local note |
|---|---|
| ASAP7/Cadence flow | `wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md` |
| package/thermal/PDN | `wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md` |
| multi-die DFT | `wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md` |
| architecture-to-physical handoff | `wiki/physical-design/signoff-checklists/architecture-to-physical-handoff-checklist.md` |
