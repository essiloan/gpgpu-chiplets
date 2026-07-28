---
title: Interface Version Capability and Compatibility Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets interface versioning
source_links:
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:wiki/design-patterns/register-map/register-schema-side-effect-and-versioning-pattern.md"
  - "url:https://www.accellera.org/downloads/standards/systemrdl"
  - "url:https://www.accellera.org/downloads/standards/ip-xact"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/interface-contract"
  - "concept/versioning"
  - "concept/register-map"
confidence: high
---

# Interface Version Capability and Compatibility Contract

## Decision

Every host-visible and MAS-visible interface shall have explicit version and capability metadata. Compatibility is checked before command dispatch, not inferred from file names or comments.

## Version Registers

| register | purpose |
|---|---|
| `IFACE_VERSION` | major/minor/patch or schema version |
| `BUILD_ID` | generated source hash or build identifier |
| `CAPABILITY_0..N` | feature bits supported by this RTL build |
| `REQUIRED_HOST_ABI` | minimum host ABI version accepted |
| `INCOMPAT_STATUS` | reason for rejected command/version |

## Versioning Rules

- Major version changes when field layout or semantics break compatibility.
- Minor version changes when new optional capability bits are added without breaking existing software.
- Patch/build changes record generated collateral updates without interface semantic change.
- Reserved bits are read as zero and ignored on write unless a later version defines them.
- Unsupported required descriptor feature bits reject the command before GPGPU release.

## Capability Examples

| bit | meaning | Phase A default |
|---|---|---|
| `CAP_POLLING_COMPLETION` | polling completion path exists | required |
| `CAP_INTERRUPT_NOTIFY` | interrupt notification path exists | optional |
| `CAP_MULTI_QUEUE` | multiple concurrent queues | false |
| `CAP_COHERENT_HOST_MEMORY` | hardware coherent host memory | false |
| `CAP_IOMMU_TRANSLATION` | full IOMMU/PASID translation | false |
| `CAP_DEBUG_TRACE` | lifecycle-gated trace visible | optional |

## Generated Collateral

```text
system_registers.rdl
address_map.yaml
interface_versions.yaml
generated headers
generated RAL
generated Markdown register table
MAS interface block
```

## Verification Hooks

1. Host ABI version mismatch is rejected deterministically.
2. Reserved capability bit in descriptor does not enable hidden behavior.
3. Generated header and CSR readback report the same version.
4. Unsupported multi-queue/coherent/IOMMU bits remain false in Phase A.
5. Source hash changes after register map regeneration.

