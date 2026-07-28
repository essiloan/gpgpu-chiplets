---
title: Security RAS Debug and Lifecycle Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/design-patterns/chiplet/security-threat-model-and-attack-surface.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local:wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md"
  - "local:wiki/design-patterns/chiplet/chiplet-boot-lifecycle-security-contract.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://www.uciexpress.org/specifications"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, signoff]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/security"
  - "concept/ras"
  - "concept/debug"
  - "concept/glossary"
confidence: high
---

# Security RAS Debug and Lifecycle Terms

This glossary normalizes terms used when architecture notes discuss security, reliability and debug. It does not create a product security certification claim.

## Security and RAS Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| threat model | attack model | Structured description of assets, attackers, entry points and mitigations. | Required context before adding security controls. | Bug list. |
| attack surface | exposure | Interfaces and states an attacker or faulty environment can influence. | Includes host interface, debug, reset, sideband and memory apertures. | Only external pins. |
| asset | protected item | Data, control path, key, configuration or service requiring protection. | Used in security architecture notes. | Register field by default. |
| trust boundary | security boundary | Boundary where assumptions or privileges change. | Chiplet, host, debug and memory map boundaries may be trust boundaries. | Clock domain. |
| lifecycle state | device lifecycle | Security/manufacturing state controlling debug, provisioning and access policy. | Local notes define minimal lifecycle/debug policy. | ISA privilege mode. |
| secure boot | authenticated boot | Boot process that verifies code/configuration before use. | Reference term for future controller/firmware planning. | Reset sequencing alone. |
| debug unlock | debug authorization | Controlled transition enabling privileged debug access. | Must be gated by lifecycle/security policy. | JTAG present. |
| RAS | reliability, availability, serviceability | Methods for detecting, containing and reporting faults. | Used for fault containment, telemetry and recovery policy. | Security only. RAS and security overlap but differ. |
| telemetry | observability data | Runtime status/counter/error data for monitoring and diagnosis. | Used in enterprise RAS architecture and UCIe-style manageability vocabulary. | Debug backdoor. |
| fault containment | containment region | Architecture boundary limiting fault propagation. | Important around HIPI endpoint, GPGPU wrapper, DRAM VIP and CSR shell. | Error logging only. |
| fatal error | unrecoverable fault | Fault requiring reset, halt or escalation. | Must have reset/fault policy and observability. | Warning counter. |
| recoverable error | correctable fault | Fault that can be corrected or retried without full reset. | Useful for ECC/parity and protocol retry discussions if implemented. | Silent data corruption. |
| ECC | error-correcting code | Coding scheme detecting and possibly correcting data errors. | CBB memory notes define local ECC/parity scope. | Parity only. |
| parity | parity bit | Simple error-detection code usually not correcting multi-bit errors. | Lightweight detection option for buffers/registers. | ECC with correction. |
| watchdog | timeout monitor | Timer detecting lack of progress. | Could support fault containment and reset sequencing. | Performance counter. |
| sticky status | latched status | Status bit retained until explicit clear. | Required for diagnosable faults and reset causes. | Live status bit. |

## Project Guardrails

- Do not expose debug or test controls as ordinary software CSRs without lifecycle policy.
- Fault handling must state containment region, reset behavior and software-visible reporting.
- Security claims require source-traceable assets, threat assumptions and verification evidence.
- Telemetry should be read-only or carefully access-controlled if it exposes sensitive state.

## Read Next

| topic | local note |
|---|---|
| threat model | `wiki/design-patterns/chiplet/security-threat-model-and-attack-surface.md` |
| RAS/fault containment | `wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md` |
| telemetry | `wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md` |
| boot/lifecycle | `wiki/design-patterns/chiplet/chiplet-boot-lifecycle-security-contract.md` |
| ECC/parity CBB | `wiki/cbb/memory/ecc-parity-syndrome-scrubber-contract.md` |
