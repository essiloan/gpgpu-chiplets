---
title: UART 16550 Debug Console Profile
type: protocol-note
status: reviewed
scope: Babel/cadence_harness optional debug serial profile
source_links:
  - "local:wiki/protocols/serial/uart.md"
  - "url:https://www.ti.com/lit/ds/symlink/pc16550d.pdf"
  - "url:https://opentitan.org/book/hw/ip/uart/"
  - "url:https://docs.kernel.org/driver-api/serial/driver.html"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/rtl"
  - "area/verification"
  - "concept/uart"
  - "concept/debug"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# UART 16550 Debug Console Profile

## Decision

UART is optional bring-up and debug plumbing. It is not a primary host interface, not a replacement for HIPI, and not a required path for command submission or model data movement.

## Local Profile

| item | rule |
|---|---|
| compatibility target | 16550-style register/FIFO behavior where a UART is instantiated. |
| default frame | 8N1 unless MAS states otherwise. |
| baud | Configurable divisor; default simulation values must be named. |
| FIFOs | Small TX/RX FIFOs with overflow/underflow/status bits. |
| interrupts | Optional; polling-first is acceptable for Phase A. |
| lifecycle | Debug UART can be disabled or locked by lifecycle/security policy. |
| clocking | RX input needs synchronizer/oversampling; CDC must be explicit if baud logic is separate. |

## Register/Status Expectations

| function | required behavior |
|---|---|
| TX write | Accept byte only when TX FIFO has space; otherwise backpressure or status error according to CSR policy. |
| RX read | Return byte and update FIFO status; empty read behavior must be specified. |
| line status | Expose RX ready, TX empty, overflow and framing/parity error if modeled. |
| baud divisor | Write only when UART is idle unless implementation defines safe update. |
| interrupt enable/status | If implemented, must be clear about write-one-to-clear or read-clear behavior. |

## Security and Integration

- UART must not expose privileged debug state when lifecycle debug is locked.
- UART traffic must not block HIPI TC0 management/status progress.
- UART logs are diagnostic evidence, not architectural completion status.
- If UART is omitted, MAS must state that debug/status uses HIPI/CSR only.

## Verification Hooks

- TX and RX byte transfer at selected baud divisor.
- FIFO full, empty and overflow behavior.
- Framing error injection if RX model supports it.
- Register side-effect and WSTRB tests through AXI4-Lite CSR path.
- Lifecycle lock prevents privileged debug output or command injection.

