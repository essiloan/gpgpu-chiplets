---
title: Register Schema Side Effect and Versioning Pattern
type: design-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets register architecture
source_links:
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:wiki/codingstyle/naming/rtl-naming-port-suffix-and-package-conventions.md"
  - "url:https://www.accellera.org/downloads/standards/systemrdl"
  - "url:https://opentitan.org/book/util/reggen/index.html"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/register-map"
  - "concept/systemrdl"
  - "concept/versioning"
confidence: high
---

# Register Schema Side Effect and Versioning Pattern

## Purpose

This pattern defines how architecture registers should be described before RTL or tests are generated. It complements the SystemRDL single-source contract by specifying side effects, versioning and compatibility expectations.

## Register Classes

| class | examples | side-effect policy |
|---|---|---|
| identity | ID, revision, feature bitmap | read-only, no side effects |
| status live | busy, link ready, queue empty | read-only live value |
| sticky status | first fault, reset cause, alert | write-one-clear or privileged clear only |
| control | enable, reset request, debug unlock | privilege/lifecycle gated |
| doorbell | launch trigger | write side effect, read behavior explicit |
| counter | beats, cycles, errors | saturating or clear-on-write policy defined |
| window config | base, limit, permission | update only while disabled/idle |
| test/debug | loopback, injection, snapshot | lifecycle gated and excluded from normal runtime |

## Required Field Metadata

```yaml
field:
  name:
  bit_range:
  access: ro | rw | rw1c | wo | w1s | rc | custom
  reset_value:
  privilege: user | privileged | debug | lifecycle_locked
  side_effect:
    read:
    write:
  clock_domain:
  clear_condition:
  update_condition:
  verification:
    directed_tests:
    assertions:
```

## Versioning Rules

- `VERSION` and `FEATURES` registers must be stable and read-only.
- New fields must default to backward-compatible disabled behavior unless a version bump states otherwise.
- Reserved fields read as zero and ignore writes unless the register contract says otherwise.
- Software-visible bit positions must not move after acceptance.
- Debug/test fields must be documented separately from normal runtime controls.

## Side-Effect Guardrails

- Do not put hidden launch side effects in ordinary configuration registers.
- Do not clear sticky fault status on read unless explicitly required and verified.
- Do not allow base/limit updates while requests can target the old window.
- Do not make one write both clear a fault and start a new command.
- Do not expose lifecycle or DFT controls as normal user-writable fields.

## Verification Hooks

| check | method |
|---|---|
| reset values match schema | generated/direct register test |
| access permissions enforced | negative CSR tests |
| reserved writes ignored | directed register test |
| sticky clear behavior correct | assertion and CSR test |
| side-effect write is single-shot | pulse/doorbell assertion |
