# CBB Catalog

Status: reviewed
Last updated: 2026-07-11
Scope: `wiki/cbb/**` plus `designs/gpgpu_chiplets/cbb/manifest.json`

## Purpose

This catalog is the lookup surface for `bb-search-cbb`, `bba-architect`, and RTL/verification agents that need to map a reusable CBB name to a wiki contract and, when available, a project-local implementation module.

## Canonical CBBs

| reuse key | implementation module | wiki contract | CDC class | primary use |
|---|---|---|---|---|
| `2ff-sync` | `cbb_sync_2ff` | `wiki/cbb/sync/2ff-sync.md` | `single-bit-or-gray-vector` | Single-bit level CDC or Gray pointer bit synchronization. |
| `reset-synchronizer` | `cbb_reset_sync` | `wiki/cbb/clock-reset/reset-synchronizer-release-contract.md` | `reset-release` | Async-assert, sync-release reset. |
| `reset-domain-controller` | `cbb_reset_domain_controller` | `wiki/cbb/clock-reset/reset-domain-controller-sequencing-contract.md` | `reset-control-plane` | Reset sequencing, drain, clock-ready and cause capture. |
| `pulse-toggle-synchronizer` | `cbb_pulse_toggle_sync` | `wiki/cbb/sync/pulse-toggle-synchronizer-contract.md` | `event-toggle` | Bounded-rate event CDC. |
| `req-ack-handshake-cdc` | `cbb_req_ack_sync` | `wiki/cbb/sync/req-ack-handshake-cdc-contract.md` | `bundled-data-four-phase-handshake` | Rare acknowledged control/data-bundle CDC with one outstanding transfer. |
| `async-fifo-gray-pointer` | `cbb_async_fifo_gray` | `wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md` | `async-fifo-gray-pointer` | Ordered multi-bit data CDC. |
| `sync-fifo` | `cbb_sync_fifo` | `wiki/cbb/fifo-buffer/sync-fifo.md` | `none` | Same-clock queueing. |
| `skid-buffer` | `cbb_skid_buffer` | `wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md` | `none` | Valid-ready backpressure/timing cut. |
| `stream-register-pipeline-cut` | `cbb_stream_register` | `wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md` | `none` | Valid-ready pipeline stage. |
| `credit-counter-outstanding-scoreboard` | `cbb_credit_scoreboard` | `wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md` | `none` | Outstanding ID/count tracking and quiescence. |
| `round-robin-arbiter` | `cbb_round_robin_arbiter` | `wiki/cbb/arbiters/round-robin-arbiter-contract.md` | `none` | Fair same-class local arbitration. |
| `fixed-priority-arbiter` | `cbb_fixed_priority_arbiter` | `wiki/cbb/arbiters/fixed-priority-arbiter-contract.md` | `none` | Deterministic emergency/priority arbitration. |
| `stream-mux` | `cbb_stream_mux` | `wiki/cbb/interconnect/stream-mux-demux-router-contract.md` | `none` | Explicit-select local valid-ready mux. |
| `stream-demux` | `cbb_stream_demux` | `wiki/cbb/interconnect/stream-mux-demux-router-contract.md` | `none` | Explicit-route local valid-ready demux. |
| `axi-lite-register-slice-decoupler` | `cbb_axi_lite_register_slice` | `wiki/cbb/interconnect/axi-lite-register-slice-decoupler-contract.md` | `none` | One-read/one-write AXI4-Lite write-join timing isolation and drain decoupling. |
| `sram-wrapper-1p-byte-enable` | `cbb_sram_1p` | `wiki/cbb/memory/sram-wrapper-1p-2p-byte-enable-contract.md` | `none` | Inferred one-port, one-cycle-read, byte-enable memory wrapper. |
| `parity-codec` | `cbb_parity_codec` | `wiki/cbb/memory/ecc-parity-syndrome-scrubber-contract.md` | `none` | Detect-only parity primitive. |
| `secded-codec` | `cbb_secded_codec` | `wiki/cbb/memory/ecc-parity-syndrome-scrubber-contract.md` | `none` | Generic single-error-correct/double-error-detect codec. |
| `clock-gate` | deferred technology wrapper | `wiki/cbb/clock-reset/clock-gate.md` | clock-control | Requires selected ICG cell, DFT, synthesis and CTS/STA evidence. |
| `cbb-assertion-formal-harness` | verification-only | `wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md` | verification-only | Bindable assertions and target matrix. |
| `cbb-parameterization-interface-style` | style-only | `wiki/cbb/wrappers/cbb-parameterization-interface-style-contract.md` | style-only | Naming, parameter and interface rules. |
| `mas-cbb-auto-reference-rules` | script-assisted | `wiki/cbb/wrappers/mas-cbb-auto-reference-rules.md` | workflow | MAS `reuse` mapping to RTL/SVA/CDC collateral. |

## Project Implementation Package

The current `gpgpu_chiplets` v2 implementation package is:

- `designs/gpgpu_chiplets/cbb/manifest.json`
- `designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv`
- `designs/gpgpu_chiplets/cbb/rtl/cdc/`
- `designs/gpgpu_chiplets/cbb/rtl/clock_reset/`
- `designs/gpgpu_chiplets/cbb/rtl/interconnect/`
- `designs/gpgpu_chiplets/cbb/rtl/memory/`
- `designs/gpgpu_chiplets/cbb/sva/gpgpu_chiplets_cbb_bind.sv`
- `designs/gpgpu_chiplets/cbb/tb/`
- `designs/gpgpu_chiplets/cbb/verification/verification_plan.yaml`
- `designs/gpgpu_chiplets/cbb/constraints/cdc_rdc_intent.yaml`
- `designs/gpgpu_chiplets/cdc/cbb_cdc_rdc_intent.yaml`
- `.claude/scripts/cbb/render_cbb_collateral.py`
- `.claude/scripts/cbb/validate_cbb_collateral.py`

## Search Terms

Use these synonyms when searching:

- CDC: `2ff`, `synchronizer`, `reset sync`, `pulse toggle`, `req ack`, `async fifo`, `gray pointer`
- Flow control: `valid ready`, `skid`, `stream register`, `fifo`, `backpressure`, `credit`, `outstanding`
- Arbitration: `round robin`, `fixed priority`, `fairness`, `starvation`, `onehot`
- Memory/RAS: `sram`, `byte enable`, `parity`, `ecc`, `syndrome`, `scrub`, `poison`
- AXI-Lite: `AW before W`, `W before AW`, `write join`, `register slice`, `decouple`, `drain`, `idle`
- Verification: `assertion`, `SVA`, `bind`, `formal`, `coverage`, `CDC waiver`

## Deferred Families

The following wiki families are not automatic RTL-generation targets:

- `clock-gate`: technology/DFT/CTS selection pending;
- `sram-wrapper-2p`: collision and read-under-write policy pending;
- `ecc-background-scrubber`: protected-memory arbitration and RAS policy pending;
- `full-axi4-register-slice`: burst/ID/ordering architecture pending.

Do not substitute the implemented parity/SECDED codecs for a complete scrubber,
or the AXI4-Lite slice for a full AXI4 data-path component.

## MAS Rule

Use the canonical `reuse key` exactly. Avoid old underscore aliases such as `sync_fifo` or `2ff_sync` in new MAS. If legacy aliases appear, normalize them before RTL generation.
