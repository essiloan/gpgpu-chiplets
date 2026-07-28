# CBB v2 Architecture and Scope

## Purpose

The `gpgpu_chiplets` common-building-block library provides project-owned RTL
for wrappers, adapters, management-plane logic, and verification harnesses. It
turns the behavioral contracts in `wiki/cbb/**` into reviewable implementation
assets without changing the frozen GPGPU core or DRAM model.

## Authority Order

Conflicts are resolved in this order:

1. `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` and its authoritative child documents.
2. Accepted PRD, architecture specification, MAS, address map, and clock/reset profile.
3. `designs/gpgpu_chiplets/cbb/manifest.json` and module-local RTL behavior.
4. `wiki/cbb/**` behavioral contracts and CBB reuse governance.
5. External standards, vendor manuals, and open-source implementation references.

The CBB library must not silently turn an informative upstream pattern into a
project architecture decision. A MAS instance remains the point where widths,
depths, clocks, reset domains, error policy, and ownership become binding.

## Frozen Project Boundary

The following rules apply to every CBB:

- no edits under `designs/gpgpu_chiplets/rtl/gpgpu`;
- no edits under `designs/gpgpu_chiplets/rtl/dram` through CBB reuse;
- no replacement of HIPI with UCIe, CXL, PCIe, BoW, AIB, or another D2D path;
- no hidden coherency, IOMMU, cache, scheduler, or runtime microarchitecture;
- no claim that CBB unit tests prove AXI, HIPI, CDC/RDC, synthesis, STA, or physical signoff;
- no technology-specific clock gate or SRAM macro until the target cell/macro contract is frozen.

## Architecture Layers

| layer | artifact | responsibility |
|---|---|---|
| behavioral contract | `wiki/cbb/**` | selection rules, observable behavior, non-goals, verification obligations |
| implementation | `rtl/**`, `manifest.json` | synthesizable project-owned modules and legal parameter ranges |
| verification | `sva/**`, `tb/**`, `verification/**` | bindable guarantees, C++ reference checks, coverage and formal target inventory |
| integration | `constraints/**`, `examples/**`, generated collateral | clock/reset intent, MAS mapping, instance evidence and release gates |

## Implemented Families

| family | implementation coverage | selected policy |
|---|---|---|
| CDC/reset | 2FF, reset synchronizer, pulse-toggle, four-phase req/ack, reset-domain controller | coordinated reset for stateful CDC; structural CDC/RDC remains mandatory |
| buffering | synchronous FIFO, Gray-pointer async FIFO, skid buffer, stream register | explicit occupancy/backpressure; no silent data drop |
| arbitration/accounting | fixed priority, round robin, credit/outstanding scoreboard | one-hot grant; round-robin pointer advances only on consume |
| local stream routing | explicit-select mux and demux | combinational route with external route-stability obligation |
| AXI4-Lite control path | one-read/one-write register slice and drain decoupler | AW/W captured independently; one outstanding read and write; drain-then-block |
| local memory | one-port byte-enable SRAM wrapper | one-cycle read; no array reset assumption; inferred implementation only |
| integrity | even/odd parity and generic extended-Hamming SECDED codec | codec only; no claim of scrub arbitration or end-to-end memory ECC |

## Deliberate Deferrals

| item | reason | promotion evidence |
|---|---|---|
| integrated clock-gate RTL | an ASIC ICG must map to a characterized cell and test-enable contract | selected library cell, synthesis mapping, CTS/STA and DFT checks |
| true 2P or 1R1W SRAM wrapper | collision and read-under-write semantics are not selected by MAS | macro/inferred model contract plus equivalence tests |
| background ECC scrubber | requires memory-port arbitration, rate, fault logging, and reset policy | concrete protected memory instance and RAS requirements |
| full AXI4 register slice | requires burst, ID, ordering, WLAST and outstanding semantics | data-fabric MAS and protocol verification plan |
| HIPI packet/link blocks | protocol-specific and already governed outside generic CBB | HIPI endpoint architecture and compliance artifacts |

## Maturity Model

| state | evidence required |
|---|---|
| `implemented` | RTL exists, manifest record is complete, lint passes |
| `unit-verified` | directed negative/positive tests pass and functional points close |
| `integration-qualified` | concrete MAS instance, project simulation, CDC/RDC and synthesis smoke pass |
| `ready-for-synth` | functional and code coverage gates pass; no blocking lint/formal/CDC gaps |
| `signoff-qualified` | project-specific STA, physical, DFT, RAS and protocol evidence pass |

The 2026-07-11 v2 baseline is `unit-verified`. It is intentionally not marked
`ready-for-synth` because code-coverage, structural CDC/RDC, synthesis, STA, and
physical gates remain open.

## Design Decisions

- New v2 modules use one primary module per file; the v1 monolithic file remains for compatibility.
- Stateful CDC protocols require both reset domains to be initialized before traffic. Independent reset recovery is not inferred.
- AXI4-Lite buffering is deliberately single-transaction. This makes AW/W joining, decoupling, reset drain, and `idle_o` auditable.
- `cbb_sram_1p` resets only wrapper control state. Software and RTL must not assume cleared array contents.
- SECDED guarantees single-bit correction and double-bit detection only. Higher error multiplicity can alias and is outside the guarantee.
- SVA is a reusable guarantee layer. Verilator+C++ scoreboards remain independent behavior evidence.

## Open Integration Risks

- wildcard CDC instance patterns must be replaced with concrete hierarchy after MAS generation;
- bundled-data req/ack timing constraints need instance-specific source/destination clocks and stable-data evidence;
- async FIFO memory implementation and pointer constraints need synthesis/CDC review in the selected technology flow;
- AXI4-Lite reset during an accepted transaction needs top-level drain/abort policy before integration;
- inferred SRAM must not be reported as an ASAP7 SRAM macro or physical memory closure;
- current code coverage is below the project synthesis-readiness threshold.
