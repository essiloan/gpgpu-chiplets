---
title: Directed Assertion Scoreboard Verification Plan for GPGPU Chiplet
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets Phase A verification
source_links:
  - "https://www.accellera.org/downloads/standards/uvm"
  - "https://verilator.org/guide/latest/example_cc.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
  - "local:/home/s8/Babel/wiki/verification/testbench-patterns/cocotb-retirement-and-verilator-cpp-policy.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, formal, cdc, rtl]
topic_tags:
  - "area/verification"
  - "area/digital-ic-design"
  - "concept/assertions"
  - "concept/scoreboard"
  - "status/design-relevant"
confidence: high
---

# Directed Assertion Scoreboard Verification Plan for GPGPU Chiplet

## Decision

Phase A should use directed tests, protocol assertions and small scoreboards before attempting a full UVM environment. UVM remains a standards reference for reusable verification vocabulary. cocotb is not a project tool for this harness; the IMC-free executable path is Verilator plus a C++ testbench.

## Verification Priorities

| Priority | Target | Rationale |
|---|---|---|
| P0 | GPGPU wrapper command packer | Wrong host_req fields make all higher tests meaningless. |
| P0 | TL-like to AXI adapter | Highest risk for ID/order/strobe/response bugs. |
| P0 | DRAM Phase A wrapper | Capacity/bank/decode behavior must not violate frozen VIP rule. |
| P0 | Firewall/address map | Prevent silent access outside valid regions. |
| P1 | HIPI host ingress model | Host load/readback/control must work but HIPI details already have separate local doc. |
| P1 | Reset/fault paths | Outstanding transaction handling must be deterministic. |
| P2 | Performance microbench | Only after functional correctness is stable. |

## Minimum Directed Tests

1. `reset_boot_status`: reset, read ID/status, verify firewall closed.
2. `host_load_dram`: host writes DRAM window through HIPI/AXI path and reads back.
3. `submit_one_kernel_descriptor`: write one launch descriptor, ring doorbell, observe packed host_req.
4. `gpgpu_mem_read_write`: synthetic raw GPU A/D request through adapter to DRAM VIP.
5. `dram_bank_select`: if two-bank wrapper enabled, hit both banks and decode error region.
6. `axi_backpressure`: stall AW/W/AR/R/B independently.
7. `fault_decode_miss`: access reserved region and verify DECERR/fault log.
8. `reset_during_outstanding`: reset while read/write outstanding and check drain/cancel/poison.
9. `locked_debug_negative`: debug/test control rejected in locked state.
10. `management_progress_under_load`: CSR read progresses while bulk memory is saturated.

## Assertion Set

```text
ready_valid_stability
no_comb_ready_valid_loop
axi_id_alloc_before_response
source_id_not_reused_while_outstanding
axi_last_matches_len
wstrb_nonzero_for_write
decode_miss_returns_error
reset_clears_or_resolves_outstanding
fault_event_eventually_visible
management_request_eventually_accepted
```

## Scoreboards

| Scoreboard | Tracks |
|---|---|
| Source/ID scoreboard | raw source ID, AXI ID, outstanding count, expected response. |
| Memory scoreboard | writes by address/strobe, expected readback, bank mapping. |
| Command scoreboard | descriptor fields, host_req pack, completion/fault. |
| Fault scoreboard | injected error, expected code, sticky/first/last fault status. |

## Coverage Floor

- Every AXI channel handshakes under at least one backpressure case.
- Every error response path is observed.
- Both success and fault completions are observed.
- Each reset state reaches a documented next state.
- Each lifecycle state gates at least one debug/test access.

## Engine Policy

| case | required path |
|---|---|
| IMC available and full SystemVerilog features needed | Xcelium SystemVerilog testbench and IMC coverage. |
| Current Chiplet_Server IMC-free regression | Verilator 5.050 plus C++ testbench and `verilator_coverage`. |
| Python co-simulation request | Reject for this project unless a future decision reopens the tool policy. |

## Escalation to UVM

Move to UVM only when directed tests and assertions are stable and randomization adds measurable value, such as many legal burst combinations, long outstanding windows or multiple masters. Until then, keep regression deterministic and easy for the harness to run on Chiplet_Server.
