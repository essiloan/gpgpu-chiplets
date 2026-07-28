---
title: Test Debug Telemetry Access Interface Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets debug DFX telemetry interface
source_links:
  - "local:wiki/design-patterns/chiplet/chiplet-manageability-dfx-and-field-service-pattern.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local:wiki/interfaces/security/error-response-fault-attribution-and-containment-interface.md"
  - "url:https://standards.ieee.org/ieee/1838/5073/"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/dfx"
  - "concept/debug"
  - "concept/telemetry"
confidence: high
---

# Test Debug Telemetry Access Interface Contract

## Decision

Debug, test and telemetry interfaces shall be explicitly lifecycle-gated and auditable. They are allowed as wrapper/shell features, not as hidden backdoors into the frozen GPGPU core.

## Access Planes

| plane | purpose | lifecycle rule |
|---|---|---|
| debug CSR | status, trace window, command/fault inspection | gated by debug/lifecycle state |
| telemetry counters | performance, stall, error and thermal/power proxies | readable in normal mode if non-sensitive |
| test access | scan/IJTAG/IEEE-1838-like planning hooks | disabled or controlled in production mode |
| error injection | verification and resiliency tests | test mode only |
| service snapshot | first-fault, last-fault, build/version, counters | privileged read |

## Interface Metadata

```yaml
dfx_interface:
  name:
  access_path: csr | test_port | trace_buffer | scan_wrapper
  lifecycle_gate:
  privilege:
  reset_behavior:
  production_default:
  audit_event:
  clear_policy:
```

## Design Rules

- Debug access must not bypass address-map or requester/security-domain checks.
- Error injection controls require explicit test mode and must be off by reset default.
- Trace buffers must define overflow, wrap and clear behavior.
- Scan/test planning may reference IEEE 1838-style die-wrapper concepts without claiming compliance unless the full standard flow is implemented.
- Telemetry counters used for PPA or performance claims must define units and sampling window.

## Verification Hooks

1. Debug CSR read is denied in locked lifecycle state.
2. Error injection bit is reset to safe value and only writable in test mode.
3. Trace overflow sets a sticky status bit.
4. Service snapshot includes build/version and first-fault state.
5. DFT/test access is present in architecture handoff but does not change functional command ABI.

