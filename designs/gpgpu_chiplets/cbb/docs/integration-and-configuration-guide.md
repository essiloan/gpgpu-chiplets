# CBB Integration and Configuration Guide

## File Lists

Use the synthesizable list for RTL compilation:

```text
-f designs/gpgpu_chiplets/cbb/rtl/filelist.f
```

Use the assertion list only in verification or formal elaboration:

```text
-f designs/gpgpu_chiplets/cbb/sva/filelist.f
```

The ECC package is deliberately first in the RTL file list. Do not reorder it
after `cbb_secded_codec.sv` or SVA modules that derive the ECC width.

## MAS Reuse Record

Every integrated instance should carry concrete values rather than only a CBB
name:

```yaml
name: u_debug_cmd_cdc
reuse: req-ack-handshake-cdc
implementation:
  file: designs/gpgpu_chiplets/cbb/rtl/cdc/cbb_req_ack_sync.sv
  module: cbb_req_ack_sync
parameters:
  DataWidth: 32
  SyncStages: 2
clock_domain: clk_sys
reset_domain: rst_sys_ni
destination_clock_domain: clk_gpgpu
destination_reset_domain: rst_gpgpu_ni
cdc_class: bundled-data-four-phase-handshake
verification:
  assertions: [data-stability, ack-single-cycle, ready-busy]
  tests: [req_ack_sync]
constraints:
  intent: designs/gpgpu_chiplets/cbb/constraints/cdc_rdc_intent.yaml
```

Required instance metadata:

- source and destination clocks/resets;
- legal parameter values and any fixed mode;
- reset-during-traffic behavior;
- error and clear policy;
- expected latency/throughput;
- assertion/bind target;
- unit, integration, CDC/RDC and synthesis evidence paths.

## Selection Rules

| need | selected CBB | reject |
|---|---|---|
| single slow level | `cbb_sync_2ff` | pulse, correlated bus, independent data bits |
| rare event that may be lost on overrun | `cbb_pulse_toggle_sync` with source-rate bound | unbounded burst |
| every sparse control transfer observed | `cbb_req_ack_sync` | streaming data or AXI/HIPI payload |
| ordered high-throughput CDC | `cbb_async_fifo_gray` | per-bit 2FF or req/ack per beat |
| same-clock elasticity | `cbb_skid_buffer` or `cbb_sync_fifo` | arbitrary ready/valid flop |
| fair shared request | `cbb_round_robin_arbiter` | fixed priority without accepted starvation |
| management CSR timing isolation | `cbb_axi_lite_register_slice` | full AXI memory path |
| wrapper-local inferred storage | `cbb_sram_1p` | scattered inferred arrays with inconsistent behavior |

## AXI4-Lite Integration Contract

`cbb_axi_lite_register_slice` implements a conservative write-join design:

1. AW and W can arrive in either order and are captured independently.
2. Neither channel is issued downstream until both halves are present.
3. AW and W then handshake independently; payload remains stable under stall.
4. B is accepted only after both downstream handshakes.
5. AR and R use an independent one-transaction path.
6. `decouple_i` blocks new idle transactions but allows the missing AW or W half of an already accepted write.
7. After partial work drains, `idle_o` becomes true and all new request ready outputs remain low while decoupled.

This policy favors reset/gating auditability over throughput. Do not replace it
with a pass-through slice without a new latency, outstanding, reset and
verification contract.

## Reset Integration

`cbb_reset_domain_controller.reset_req_no` is a request, not a destination
reset tree. Connect each bit to a dedicated `cbb_reset_sync` in the destination
clock domain. During `StateDrain`, `busy_o` is high but reset remains released;
the controller asserts reset only after idle or timeout.

Top-level logic must prevent new AXI/HIPI requests while drain is in progress.
The controller sees only `domain_idle_i`; it cannot prove that ingress is closed.

## Memory and ECC Integration

- Treat `cbb_sram_1p.addr_i` as a word address.
- `rvalid_o` is asserted for one cycle after an accepted legal read.
- Wrapper reset does not clear `mem_q`.
- Byte enable zero is a legal no-op write.
- `cbb_secded_codec` protects a codeword but does not store ECC, capture an address, increment a counter, or arbitrate scrub writes.
- A protected SRAM requires an explicit wrapper that combines storage, codec, fault logging, poison policy, and optional scrub arbitration.

## Technology Mapping

| generic asset | integration replacement point |
|---|---|
| `cbb_sram_1p` inferred array | selected memory macro wrapper with equivalent byte/read/error semantics |
| `cbb_sync_2ff` attributes | Cadence/ASAP7-specific synchronizer recognition and placement constraints |
| reset request tree | destination reset synchronizers plus CTS/RDC treatment |
| clock enable | characterized ICG wrapper only after cell selection; no combinational gated-clock assignment |

An inferred memory passing Verilator and Genus is not evidence of an SRAM macro,
ASAP7 memory compiler, or physical memory closure.

## Validation Commands

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/cbb/validate_cbb_collateral.py --root . --design gpgpu_chiplets
$BB_CAD_PYTHON designs/gpgpu_chiplets/cbb/tb/tools/run_regression.py
```

The runner hashes RTL/SVA/TB inputs, writes per-target logs and coverage files,
merges coverage with `verilator_coverage`, and emits
`designs/gpgpu_chiplets/cbb/generated/test_report.json`.

## Known Verilator Limitation

Verilator 5.050 successfully lints the bind deck, but coverage-enabled model
generation with bound concurrent SVA triggers an upstream internal localization
error. Therefore:

- `lint-sva` elaborates the complete bind deck;
- C++ coverage builds compile the synthesizable RTL list and use independent C++ checkers;
- Xcelium/Jasper or a future fixed Verilator release must execute the bound SVA before integration qualification.

This split is recorded as a tool limitation, not an SVA pass claim.
