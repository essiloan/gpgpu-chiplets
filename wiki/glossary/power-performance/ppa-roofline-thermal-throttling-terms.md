---
title: PPA Roofline Thermal and Throttling Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/design-patterns/power-performance/ppa-telemetry-throttling-and-roofline-governance-pattern.md"
  - "local:wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md"
  - "local:wiki/physical-design/thermal/package-thermal-si-pi-risk-register.md"
  - "local:wiki/physical-design/ir-em-power/rail-analysis-ir-em-power-evidence-contract.md"
  - "local:wiki/synthesis/clock-gating/power-activity-and-toggle-evidence-contract.md"
  - "local:wiki/source-digests/academic/performance-benchmark-source-digest-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "power"
  - "signoff"
topic_tags:
  - "area/computer-architecture"
  - "area/physical-design"
  - "concept/performance-model"
  - "concept/power"
  - "concept/glossary"
confidence: high
---

# PPA Roofline Thermal and Throttling Terms

This glossary connects workload performance terms to power, physical and observability terms. It prevents architecture-level performance vocabulary from being mistaken for RTL timing or silicon evidence.

## PPA and Performance Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| PPA | power, performance, area | Combined implementation quality dimensions. | Used for architecture governance and QoR trade-off review. | A single score. |
| QoR | quality of results | Tool/report metrics such as timing, area, power and congestion. | Synthesis/PD comparisons require same scope and constraints. | Workload performance. |
| throughput | rate | Work completed per unit time, often operations/s or bytes/s. | Needs workload, frequency and measurement/model assumptions. | Clock frequency alone. |
| latency | response time | Time from request/start to response/completion. | Command, AXI, memory and kernel launch paths need separate latency definitions. | STA path delay alone. |
| bandwidth | data rate | Bytes or transfers per second through a path. | Must specify bus width, frequency, efficiency and traffic pattern. | Capacity of a FIFO. |
| utilization | resource use fraction | Fraction of compute, memory, fabric or physical resource used. | Used for occupancy, congestion and PD planning with context. | Correctness. |
| occupancy | resident workload | Degree to which GPU execution resources hold active work. | GPGPU performance term only when local model/counter supports it. | FIFO occupancy. |
| arithmetic intensity | ops per byte | Ratio of compute operations to memory traffic. | Roofline and TinyStories workload analysis term. | AXI bus efficiency. |
| roofline model | roofline | Model comparing achievable performance against compute and memory ceilings. | Used to structure performance expectations, not to prove RTL throughput. | Timing closure model. |
| memory-bound | bandwidth-limited | Workload regime constrained primarily by memory bandwidth/latency. | Guides fabric/DRAM/VIP bottleneck analysis. | AXI protocol error. |
| compute-bound | execution-limited | Workload regime constrained primarily by compute resources. | Requires compute throughput and scheduling assumptions. | Synthesis timing critical path. |
| batching | request grouping | Processing multiple jobs/tokens/items together to improve utilization. | Relevant to LLM/TinyStories architecture notes. | AXI burst by default. |
| KV cache | key-value cache | Transformer inference storage for attention key/value tensors. | Workload/memory sizing term for AI accelerator analysis. | Hardware cache coherence. |
| telemetry counter | performance counter | Counter exposing runtime observations such as traffic, errors or stalls. | Must have clear reset, width, overflow and read semantics. | Debug-only hidden state. |
| stall | wait state | Period where work cannot progress due to dependency, resource or backpressure. | Useful for scoreboards and performance counters. | Deadlock. |
| throttling | rate limiting | Intentional reduction of issue rate, frequency or activity to manage power/thermal/fault limits. | Architecture notes should state trigger, action and observability. | Accidental backpressure. |
| activity factor | toggle activity | Fraction or rate of signal switching used for power estimation. | Power estimates require activity source and scenario. | Functional coverage. |
| clock-gating efficiency | gated activity benefit | Effectiveness of reducing clock toggles through clock gating. | Must be backed by synthesis/power reports or activity analysis. | Correctness of ICG insertion. |
| thermal budget | temperature envelope | Allowed thermal operating constraint and margin. | Package/3D planning risk term. | Power number alone. |
| SI | signal integrity | Signal quality concern involving noise, coupling and timing effects. | Package/PHY/high-speed D2D planning term. | Functional protocol compliance. |
| PI | power integrity | Supply quality concern including IR drop, noise and decoupling. | PDN and package planning term. | Power management policy. |
| rail analysis | power-grid analysis | Analysis of voltage drop/current behavior on power rails. | Local Voltus/Innovus rail-analysis evidence term. | Genus power estimate. |

## Project Guardrails

- Do not use roofline or workload estimates as proof of RTL throughput.
- PPA conclusions must name evidence type: model, simulation, synthesis, physical report or signoff report.
- Thermal/SI/PI terms are risk and planning vocabulary until package/PD evidence exists.
- Telemetry counters need interface semantics before they can be used for software-visible observability.

## Read Next

| question | local note |
|---|---|
| How is PPA governed? | `wiki/design-patterns/power-performance/ppa-telemetry-throttling-and-roofline-governance-pattern.md` |
| How is TinyStories modeled? | `wiki/design-patterns/ai-accelerator/tinystories-workload-and-roofline-performance-model.md` |
| What thermal/SI/PI risks exist? | `wiki/physical-design/thermal/package-thermal-si-pi-risk-register.md` |
| How is rail evidence handled? | `wiki/physical-design/ir-em-power/rail-analysis-ir-em-power-evidence-contract.md` |
| How is power activity captured? | `wiki/synthesis/clock-gating/power-activity-and-toggle-evidence-contract.md` |
