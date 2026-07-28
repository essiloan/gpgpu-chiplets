---
title: "Enterprise Architecture Wiki Expansion Plan for GPGPU Chiplet"
type: agent-knowledge-note
status: reviewed
scope: "Babel/cadence_harness gpgpu_chiplets enterprise architecture wiki expansion"
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/.claude/references/knowledge_taxonomy.md"
  - "https://www.iso.org/standard/50508.html"
  - "https://www.nasa.gov/reference/nasa-systems-engineering-handbook/"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [idea, architecture, mas, rtl, verification, physical-design, signoff]
topic_tags: [area/chiplet, area/digital-ic-design, concept/architecture-governance, status/design-relevant]
confidence: high
---

# Enterprise Architecture Wiki Expansion Plan for GPGPU Chiplet

## Objective

This plan expands the Babel local knowledge base from interface-level notes into an enterprise-grade architecture knowledge set. The target is not more generic background; it is a reusable architecture decision surface for `designs/gpgpu_chiplets` that can drive PRD, ARCH, MAS, RTL, verification and physical-design handoff without live external retrieval.

## Gap Summary

Existing wiki entries already cover HIPI, Ventus GPGPU, AXI wrapper contracts, DRAM VIP boundary, non-coherent DMA, register single-source, DFT, verification and physical-flow checklists. The remaining gaps are enterprise architecture disciplines:

- architecture viewpoints and governance;
- requirements traceability and phase gates;
- system context / ConOps / operational scenarios;
- workload sizing, roofline and ML inference metrics;
- traffic matrix and latency budget;
- fabric QoS, deadlock and arbitration policy;
- memory hierarchy and data placement;
- host runtime ABI and command queue;
- address/requester/security domain model;
- package, thermal, PDN and 3D-IC planning;
- power management and lifecycle-resilient boot;
- threat modeling, RAS, telemetry and observability;
- architecture-to-verification and architecture-to-PD handoff.

## New Wiki Package

| Path | Purpose |
|---|---|
| `wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md` | ISO 42010-like viewpoints and architecture decision governance. |
| `wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md` | Requirements, verification methods, phase gates and evidence matrix. |
| `wiki/design-patterns/chiplet/system-context-conops-and-use-case-architecture.md` | External host, accelerator, failure and maintenance operational scenarios. |
| `wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md` | Workload sizing, roofline, TTFT/TPS and MLPerf-style metrics. |
| `wiki/design-patterns/chiplet/traffic-matrix-bandwidth-latency-budget.md` | End-to-end traffic classes, bandwidth, latency and queueing budget. |
| `wiki/design-patterns/noc/internal-fabric-qos-deadlock-architecture.md` | AXI fabric, arbitration, QoS, timeout and deadlock policy. |
| `wiki/design-patterns/cache-memory/gpgpu-memory-hierarchy-and-data-placement.md` | Weight/KV/activation placement, local memory, scratchpad, cache and DRAM windowing. |
| `wiki/interfaces/chiplet-boundary/host-runtime-command-queue-abi-architecture.md` | Host ABI, command descriptors, completion/fault path and polling-first policy. |
| `wiki/interfaces/chiplet-boundary/address-map-requester-security-domain-architecture.md` | Address regions, requester IDs, security domains, firewall and error attribution. |
| `wiki/physical-design/power-plan/chiplet-package-thermal-pdn-architecture.md` | 3D package, thermal, PDN, HBM/TSV and physical architecture inputs. |
| `wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md` | Power states, reset sequencing, clock gating and safe recovery. |
| `wiki/design-patterns/chiplet/firmware-management-boot-resiliency-architecture.md` | Firmware management, boot resiliency and platform firmware recovery concepts. |
| `wiki/design-patterns/chiplet/security-threat-model-and-attack-surface.md` | Threat model, attack surface, debug/security lifecycle and mitigation plan. |
| `wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md` | Enterprise RAS, telemetry schema, counters and observability. |
| `wiki/verification/testbench-patterns/architecture-to-verification-traceability.md` | Requirements-to-test mapping and coverage evidence. |
| `wiki/physical-design/signoff-checklists/architecture-to-physical-handoff-checklist.md` | Architecture assumptions to Genus/Innovus/LEC/STA/PD evidence handoff. |
| `wiki/source-digests/official/enterprise-chiplet-architecture-source-map-2026-07-09.md` | Source family map for this expansion. |

## Rules for Agents

- Treat these notes as project-local architecture constraints and checklists, not as raw external standards.
- HIPI remains the only D2D protocol for this design.
- Ventus/GPGPU and DRAM VIP core RTL remain frozen; architecture documents may only strengthen wrappers, contracts, tests and handoff gates.
- If external sources conflict with `idea/gpgpu-chiplets.md`, preserve the conflict and follow the project-local authority until the user changes the project boundary.

