---
title: Interface Register Interrupt and Debug Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/interfaces/schema/mas-interface-schema-and-handoff-contract.md"
  - "local:wiki/interfaces/register-map/systemrdl-register-single-source-contract.md"
  - "local:wiki/interfaces/register-map/csr-side-effect-atomicity-and-clear-semantics-contract.md"
  - "local:wiki/interfaces/interrupt/event-interrupt-alert-register-interface-contract.md"
  - "local:wiki/interfaces/debug-dfx/test-debug-telemetry-access-interface-contract.md"
  - "local:wiki/design-patterns/command-queue/command-queue-doorbell-dispatch-architecture.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "concept/interface"
  - "concept/register-map"
  - "concept/glossary"
confidence: high
---

# Interface Register Interrupt and Debug Terms

This glossary routes agents through interface contracts, register maps, interrupt/event paths and debug/DFx access terms. Detailed rules remain in `wiki/interfaces`.

## Interface and Register Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| interface contract | port contract | Source-traceable description of signals, timing, reset, ordering and error behavior. | Required before connecting wrappers, CBBs, protocol adapters and testbench monitors. | Verilog port list only. |
| port map | signal binding | Mapping between logical interface fields and RTL ports. | Used for MAS handoff and wrapper integration. | Address map. |
| interface schema | MAS schema | Structured interface record used to pass width, clock, reset, protocol and ownership information. | Prevents agents from inventing missing widths or resets during RTL work. | Free-form design prose. |
| ABI | application binary interface | Software-visible contract for command descriptors, buffers, registers and events. | Host runtime command queue and DMA buffer notes use ABI vocabulary. | Internal RTL protocol. |
| register map | CSR map, MMIO map | Addressed set of software-visible registers and fields. | Wrapper control/status should follow the SystemRDL single-source contract when adopted. | RISC-V architectural CSR. |
| CSR | control/status register | Register carrying control, status, configuration or debug information. | In local docs, qualify whether it is memory-mapped wrapper CSR or ISA CSR. | Any internal flop. |
| SystemRDL | register description language | Language for describing register maps and generating collateral. | Preferred single-source pattern for register schema when used. | Handwritten spreadsheet with no generation path. |
| RAL | register abstraction layer | Verification model of register behavior and access paths. | Future UVM-friendly representation of local register maps. | RTL register file. |
| side effect | access side effect | Register behavior triggered by read/write beyond storing a value. | Must be documented for W1C, clear-on-read, doorbell and status fields. | Ordinary RW storage. |
| W1C | write-one-to-clear | Field where writing `1` clears a status bit. | Common for sticky fault/event registers. | Write-zero-to-clear or read-clear. |
| sticky bit | sticky status | Status bit that remains set until explicit clear or reset. | Required for diagnosable fault, interrupt and reset-cause reporting. | Live combinational status. |
| capability register | feature register | Readable register advertising supported features or versioned options. | Useful for compatibility and future extension without changing ABI silently. | Configuration register that changes behavior. |
| version register | compatibility ID | Register exposing interface or RTL package version. | Supports driver/testbench compatibility checks. | Git commit hash unless explicitly encoded. |
| doorbell | kick register, notify register | Software-visible write used to notify hardware of new work. | Command queue dispatch uses doorbell vocabulary. | Interrupt, which usually notifies software. |
| command descriptor | work descriptor | Structured memory/register record describing work to execute. | Host runtime ABI and scoreboards should use descriptor field names consistently. | AXI transaction. |
| event | completion event | Hardware-visible or software-visible occurrence such as completion, fault or threshold. | Routed to polling registers, optional interrupts or telemetry. | Clock event in HDL sensitivity list. |
| interrupt | IRQ | Hardware notification to software that attention is needed. | Optional/polling-first paths must state interrupt enable, status and clear semantics. | Alert or doorbell. |
| alert | fault alert | Escalated error/security notification that may require containment. | Used by RAS/security interface notes. | Informational interrupt only. |
| polling | status polling | Software repeatedly reads status instead of relying on interrupt delivery. | Current local notes often prefer polling-first optional interrupt delivery. | Busy-wait inside RTL. |
| debug access | debug port, DFD access | Privileged access path for inspection or service. | Must be gated by lifecycle/security policy. | Ordinary software CSR access. |
| telemetry access | observability register path | Read path for counters, status and fault evidence. | Supports enterprise RAS and performance analysis. | Debug backdoor. |
| error response | protocol error, DECERR/SLVERR | Interface-visible error indication from a transaction or target. | Must map to fault attribution and status when software-visible. | ISA trap unless explicitly bridged. |
| fault attribution | blame assignment | Mapping from observed fault to source, containment region and software-visible cause. | Required for diagnosable reset/fault handling. | Raw error bit with no context. |

## Project Guardrails

- Do not call a register "CSR" without specifying ISA CSR versus memory-mapped wrapper CSR.
- Side effects must state atomicity, clear behavior and reset value.
- Interrupt presence does not replace polling/status registers unless the ABI says so.
- Debug and telemetry paths must not bypass lifecycle/security policy.

## Read Next

| question | local note |
|---|---|
| What interface metadata is required in MAS? | `wiki/interfaces/schema/mas-interface-schema-and-handoff-contract.md` |
| How should register maps be single-sourced? | `wiki/interfaces/register-map/systemrdl-register-single-source-contract.md` |
| How are CSR side effects defined? | `wiki/interfaces/register-map/csr-side-effect-atomicity-and-clear-semantics-contract.md` |
| How do events and interrupts behave? | `wiki/interfaces/interrupt/event-interrupt-alert-register-interface-contract.md` |
| How is command dispatch exposed? | `wiki/design-patterns/command-queue/command-queue-doorbell-dispatch-architecture.md` |
