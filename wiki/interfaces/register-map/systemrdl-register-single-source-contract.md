---
title: Register Single Source Contract with SystemRDL
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets register-map
source_links:
  - "https://www.accellera.org/downloads/standards/systemrdl"
  - "https://opentitan.org/book/util/reggen/index.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/register-map"
  - "concept/systemrdl"
  - "status/design-relevant"
confidence: high
---

# Register Single Source Contract with SystemRDL

## Decision

`gpgpu_chiplets` shall maintain address maps, registers, interrupts and error codes from a single machine-readable source. SystemRDL is the preferred standard-backed format; an equivalent YAML/HJSON flow is acceptable only if it generates the same collateral and is validated.

## Evidence

Accellera describes SystemRDL as a register description language for generating consistent views such as RTL and documentation. OpenTitan's `reggen` demonstrates a high-quality open hardware pattern: one register description can generate documentation, RTL, headers and validation collateral.

Project inference: the Babel harness should not let Markdown tables, RTL decode, software headers and verification RAL drift independently.

## Required Artifacts

```text
designs/gpgpu_chiplets/arch_spec/REG/system_registers.rdl
designs/gpgpu_chiplets/arch_spec/ID/address_map.yaml
designs/gpgpu_chiplets/arch_spec/ID/interrupt_map.yaml
designs/gpgpu_chiplets/arch_spec/ID/error_code.yaml
designs/gpgpu_chiplets/rtl/generated/csr/
designs/gpgpu_chiplets/verif/ral/
designs/gpgpu_chiplets/reports/registers.md
```

If SystemRDL tooling is not ready, the same contract may start as YAML/HJSON, but the source must remain singular and generated outputs must be marked generated.

## Minimum Register Blocks

| Block | Purpose |
|---|---|
| `CHIPLET_ID` | version, build ID, capability, frozen feature bits. |
| `BOOT_STATUS` | reset cause, lifecycle state, controller state. |
| `HIPI_LINK` | link state, profile match, lane mask, retry/error counters. |
| `GPGPU_CMD` | launch descriptor, doorbell, completion, fault. |
| `GPGPU_STATUS` | inst/cycle counters, busy/drain/watchdog, icache invalidate. |
| `DRAM_STATUS` | capacity mode, bank select, read/write counters, poison/error. |
| `FIREWALL` | aperture base/limit/permission, default-deny status. |
| `RAS_LOG` | first fault, last fault, sticky fatal/correctable counters. |
| `DEBUG_DFX` | debug lock, test mode, loopback/error injection controls. |

## Register Design Rules

- Every register field must have reset value, access type, privilege/security policy and side effect.
- Write-one-to-clear status bits must not share words with normal RW control unless explicitly justified.
- Doorbells should be edge/one-shot semantics, not ordinary persistent RW bits.
- Fault and completion information must be readable after error paths, including data plane hang.
- Debug/test controls must be lifecycle-gated.
- Generated headers, RAL and Markdown must include version/hash of the source file.

## Verification

Checks:

- Generated doc/header/RAL/RTL decode are regenerated from the same source.
- No handwritten duplicate register map exists without a pointer to the source.
- CSR smoke test reads reset defaults.
- Access policy negative tests cover locked debug, default-deny firewall and reserved address.
- Handoff gate records source hash in `ready-for-rtl.md`.

## Search Terms

`SystemRDL`, `reggen`, `register single source`, `RAL`, `address_map.yaml`, `interrupt_map`, `error_code`, `doorbell`, `fault queue`.

