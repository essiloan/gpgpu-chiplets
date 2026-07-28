# GPGPU Chiplets CBB Library

## Purpose

This directory contains project-owned common building blocks for
`designs/gpgpu_chiplets` wrappers, adapters, management logic and verification
harnesses. The library implements selected contracts from `wiki/cbb/**` while
preserving the frozen GPGPU and DRAM boundaries.

Current library version: `0.2.0` (2026-07-11).

Current maturity: `unit-verified`; `ready_for_synth=false`.

## Directory Map

| path | purpose |
|---|---|
| `manifest.json` | machine-readable module inventory, maturity, tests, limitations and open gates |
| `rtl/filelist.f` | deterministic synthesizable file list |
| `rtl/gpgpu_chiplets_cbb.sv` | compatibility file containing the ten v1 modules |
| `rtl/cdc/` | four-phase req/ack bundled-data CDC |
| `rtl/clock_reset/` | per-domain drain/timeout/reset sequencing |
| `rtl/interconnect/` | stream mux/demux and AXI4-Lite register slice/decoupler |
| `rtl/memory/` | one-port SRAM, parity and generic SECDED codec |
| `sva/` | bindable safety properties and verification file list |
| `tb/` | Verilator+C++ test sources, wrappers, Makefile and evidence runner |
| `formal/` | formal target/assumption inventory; not a proof result |
| `verification/` | requirement-to-test and coverage plan |
| `constraints/` | CDC/RDC intent, lint waiver ledger and exact-path constraint template |
| `examples/` | linted management-plane integration example |
| `docs/` | architecture, module, integration, verification, provenance and release notes |
| `generated/` | reproducible reuse manifest, logs, coverage and test report |

## Implemented Modules

The v2 manifest contains 18 modules:

- CDC/reset: `cbb_sync_2ff`, `cbb_reset_sync`, `cbb_pulse_toggle_sync`,
  `cbb_req_ack_sync`, `cbb_reset_domain_controller`;
- buffering: `cbb_sync_fifo`, `cbb_async_fifo_gray`, `cbb_skid_buffer`,
  `cbb_stream_register`;
- arbitration/accounting: `cbb_fixed_priority_arbiter`,
  `cbb_round_robin_arbiter`, `cbb_credit_scoreboard`;
- interconnect: `cbb_stream_mux`, `cbb_stream_demux`,
  `cbb_axi_lite_register_slice`;
- memory/integrity: `cbb_sram_1p`, `cbb_parity_codec`, `cbb_secded_codec`.

Technology-specific clock gating, true two-port SRAM, a background scrubber,
and a full AXI4 register slice remain explicitly deferred.

## Scope Boundary

Allowed:

- wrapper-level clock/reset/CDC primitives;
- valid-ready timing isolation, small FIFOs and local routing;
- management-plane AXI4-Lite timing/decoupling;
- outstanding transaction accounting;
- wrapper-local inferred memories and integrity codecs;
- assertions, unit tests, formal targets and generated MAS reuse collateral.

Forbidden or not proven:

- modifying frozen GPGPU or DRAM core RTL/parameters;
- using generic CBB checks as AXI or HIPI compliance evidence;
- claiming SRAM macro, ASAP7 physical, CDC/RDC, formal, synthesis or signoff
  closure from unit simulation;
- introducing cocotb for new verification work;
- implementing a combinational clock gate or unselected technology macro.

## Validation

Run from `~/Babel`:

```bash
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/cbb/validate_cbb_collateral.py --root . --design gpgpu_chiplets
$BB_CAD_PYTHON designs/gpgpu_chiplets/cbb/tb/tools/run_regression.py
```

The runner performs RTL/SVA/example lint, builds ten Verilator+C++ targets,
writes per-target logs and `coverage.dat`, merges coverage with
`verilator_coverage`, hashes inputs, and emits `generated/test_report.json`.

The staged v2 baseline passed 10/10 tests and 59/59 functional points. Real
line/branch/toggle coverage was produced but remained below project synthesis
readiness thresholds. The generated report therefore remains fail-closed with
`ready_for_synth=false`.

## Integration Rule

A MAS reuse entry must name the reuse key, implementation module/file,
parameters, source and destination clock/reset domains, CDC class, verification
targets, constraint intent and limitations. Example:

```yaml
name: u_debug_cmd_cdc
reuse: req-ack-handshake-cdc
implementation:
  file: designs/gpgpu_chiplets/cbb/rtl/cdc/cbb_req_ack_sync.sv
  module: cbb_req_ack_sync
parameters: {DataWidth: 32, SyncStages: 2}
clock_domain: clk_sys
destination_clock_domain: clk_gpgpu
reset_domain: rst_sys_ni
destination_reset_domain: rst_gpgpu_ni
cdc_class: bundled-data-four-phase-handshake
```

Start with `docs/architecture-and-scope.md`, then read
`docs/module-contract-matrix.md` and `docs/integration-and-configuration-guide.md`.
