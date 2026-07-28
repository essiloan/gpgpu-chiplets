---
title: CBB RTL and Microarchitecture Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/governance/cbb-reuse-governance-and-selection-matrix.md"
  - "local:wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
  - "local:wiki/codingstyle/systemverilog/lowrisc-opentitan-rtl-style-contract.md"
  - "url:https://github.com/pulp-platform/common_cells"
  - "url:https://opentitan.org/book/hw/ip/prim/index.html"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, synthesis]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/cbb"
  - "concept/microarchitecture"
  - "concept/glossary"
confidence: high
---

# CBB RTL and Microarchitecture Terms

This glossary covers reusable RTL and microarchitecture vocabulary used in CBB notes. It helps agents search for the correct primitive before inventing a local implementation.

## RTL Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| CBB | common building block | Reusable RTL primitive with defined interface, parameters, behavior and verification requirements. | `wiki/cbb` is the local CBB contract library. | Random utility module. |
| primitive | prim | Low-level reusable hardware block, often technology-independent wrapper. | Used for synchronizers, gates, FIFOs, arbiters, ECC and register slices. | Foundry standard cell only. |
| wrapper | shell | Logic around a frozen IP/core that adapts protocol, reset, clock, register and debug interfaces. | Allowed integration layer for frozen GPGPU/DRAM VIP. | Modifying the frozen core. |
| adapter | bridge | Logic translating one interface contract to another. | GPGPU TL-like to AXI adapter and HIPI/AXI boundaries. | Pipeline register. |
| pipeline stage | pipe stage | Registered stage separating combinational logic for timing or throughput. | Must preserve protocol semantics when inserted in valid-ready paths. | Protocol transaction. |
| register slice | pipeline cut | Protocol-aware pipeline element. | Preferred term for AXI or valid-ready cuts. | Arbitrary flop insertion. |
| skid buffer | elastic buffer | Small valid-ready buffer that absorbs one-cycle backpressure timing. | Default CBB for ready path timing. | Sync FIFO or async FIFO. |
| arbiter | grant selector | Block selecting one requester from many. | Fixed-priority and round-robin CBBs carry different fairness assumptions. | QoS policy. |
| mux/demux/router | selector/splitter | Logic selecting or distributing traffic among paths. | Must state arbitration, backpressure and ordering semantics. | Combinational case statement without protocol contract. |
| scoreboard | outstanding tracker | Hardware or verification structure tracking issued/completed operations. | Used for credit counters, AXI outstanding and testbench checking. | Performance counter only. |
| credit counter | credit-based flow control | Counter representing available or outstanding capacity. | Useful for queues and bounded outstanding transactions. | Valid-ready handshake. |
| one-hot | one-hot encoded | Encoding where at most or exactly one bit is set. | Common assertion target for grants, FSMs and mux selects. | Binary encoded ID. |
| parameter | generic | Compile/elaboration-time configuration value. | CBB parameters must have documented legal ranges. | Runtime CSR. |
| generate block | elaboration construct | SystemVerilog construct creating repeated/conditional structure at elaboration. | Useful for parameterized CBBs. | Runtime loop. |
| latch | level-sensitive storage | Storage transparent during an enable phase. | Generally avoided except approved clock-gate idioms or technology cells. | Flip-flop. |
| X-propagation | unknown propagation | Simulation unknown-state behavior. | Used to catch reset/init bugs but not sufficient physical proof. | Metastability. |

## Project Guardrails

- A CBB must have interface, parameter, behavior, verification and misuse sections before broad reuse.
- Adding a CBB is not enough; update generated manifests, SVA binds and CDC/waiver references when applicable.
- Do not use an arbiter term without specifying fairness and starvation assumptions.
- Do not use a register slice term unless backpressure and reset behavior remain protocol-safe.

## Read Next

| topic | local note |
|---|---|
| CBB selection | `wiki/cbb/governance/cbb-reuse-governance-and-selection-matrix.md` |
| round-robin/fixed priority | `wiki/cbb/arbiters/round-robin-arbiter-contract.md` |
| stream cut | `wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md` |
| CBB style | `wiki/cbb/wrappers/cbb-parameterization-interface-style-contract.md` |
| assertion harness | `wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md` |
