---
title: Directed Wrapper and Adapter Testbench Patterns
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness wrapper adapter directed tests
source_links:
  - "local:wiki/interfaces/verification/interface-assertion-scoreboard-and-coverage-contract.md"
  - "local:wiki/protocols/bus/axi-protocol-checker-coverage-and-negative-tests.md"
  - "local:wiki/verification/verilator-cpp/verilator-cpp-testbench-contract.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, rtl]
topic_tags: [area/verification, area/rtl, concept/testbench, concept/axi]
confidence: high
---

# Directed Wrapper and Adapter Testbench Patterns

## Pattern

Wrapper and adapter verification should start with directed tests because the intended legal behavior is narrow and architecture-defined. Random testing is useful after scoreboards and negative checks are stable.

## Testbench Building Blocks

| block | role |
|---|---|
| driver | emits legal and illegal transactions at interface boundaries. |
| monitor | captures accepted transfers after ready/valid handshakes. |
| scoreboard | predicts expected completion, response, data and fault state. |
| assertion bind | checks local temporal invariants independent of test sequence. |
| coverage tracker | maps test progress to FTP IDs and code coverage. |

## Wrapper Test Patterns

| pattern | stimulus | checker |
|---|---|---|
| reset defaults | reset, read status/CSR, sample outputs. | defaults match MAS, no unknown visible outputs. |
| legal transaction | one well-formed operation. | completion observed, no fault, scoreboard matches. |
| illegal transaction | reserved address, malformed descriptor or denied mode. | deterministic error response and fault log. |
| backpressure | hold ready low on one channel at a time. | payload stable, no lost or duplicated transfer. |
| reset during outstanding | issue request, reset before response. | drain/cancel/poison behavior matches architecture. |

## AXI Adapter Notes

- Treat AW, W, B, AR and R channels independently.
- Track ID and source ownership before accepting responses.
- Verify `LAST` against burst length even if Phase A uses simple bursts.
- For writes, check byte strobe behavior and partial-write policy.
- For decode errors, confirm no data path side effect occurs.

## Anti-Patterns

- A smoke run that only reaches `$finish`.
- A scoreboard that trusts DUT response fields as expected values.
- A random test without targeted negative cases.
- A waveform-only debug note as signoff evidence.

