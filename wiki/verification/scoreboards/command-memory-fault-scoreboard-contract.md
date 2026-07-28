---
title: Command Memory and Fault Scoreboard Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness command memory fault scoreboards
source_links:
  - "local:wiki/verification/testbench-patterns/gpgpu-chiplet-verification-plan-contract.md"
  - "local:wiki/interfaces/register-map/register-side-effect-and-ral-contract.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, rtl]
topic_tags: [area/verification, concept/scoreboard, concept/memory, concept/fault]
confidence: high
---

# Command Memory and Fault Scoreboard Contract

## Purpose

This note defines three lightweight scoreboards required around the GPGPU chiplet wrapper: command, memory and fault. They are intentionally small enough to implement in C++ for Verilator or SystemVerilog for Xcelium.

## Command Scoreboard

| tracked field | reason |
|---|---|
| descriptor sequence | verifies doorbell maps to the intended launch. |
| accepted command | prevents duplicate or dropped command acceptance. |
| packed host request | checks wrapper field mapping into frozen GPGPU ports. |
| completion code | distinguishes success, busy, denied, malformed and reset-failed. |

## Memory Scoreboard

| tracked field | reason |
|---|---|
| address | validates decode, bank select and alignment policy. |
| byte mask | validates partial write behavior. |
| expected data | readback model for wrapper-visible memory path. |
| response | tracks OKAY/error class separately from data. |

## Fault Scoreboard

| tracked field | reason |
|---|---|
| injected fault | source of expected error. |
| first fault | sticky retention check. |
| last fault | diagnostic update check if implemented. |
| clear event | verifies clear authority and side effect. |

## Cross-Scoreboard Rules

- A denied command cannot also be marked successful.
- A decode miss cannot update the memory model.
- A reset-failed command must correspond to a reset-during-outstanding scenario.
- Fault status readback must match the fault scoreboard, not only the current bus response.

## Minimum Evidence

Each scoreboard must emit mismatch count, first mismatch detail and covered scenario count. A test with zero scoreboard comparisons is smoke evidence only.

