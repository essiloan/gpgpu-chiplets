---
title: Babel Local Authority and Evidence Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness local authority sources
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "idea"
  - "architecture"
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags: [area/chiplet, area/eda-tools, concept/provenance, concept/local-authority]
confidence: high
---

# Babel Local Authority and Evidence Source Digest

## Purpose

This digest identifies the local sources that outrank external references when an agent is working inside `~/Babel`. It is intended to prevent source drift after external retrieval expands the wiki.

## Local Authority Families

| Family | Path or pattern | Use | Notes |
|---|---|---|---|
| Project idea boundary | `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` | GPGPU chiplet architecture constraints, banned options, phase boundaries | Highest authority for project intent. |
| Frozen GPGPU RTL | `designs/gpgpu_chiplets/rtl/gpgpu/**` | Port facts, integration constraints, wrapper boundary | Do not infer exact ports from external GPGPU sources. |
| Phase A DRAM VIP | `designs/gpgpu_chiplets/rtl/dram/DRAM_AXI_VIP.sv` | Current functional DRAM model behavior | Not evidence of product HBM/3D DRAM timing. |
| Harness references | `.claude/references/*.md` | Tool versions, PDK assets, source policy, taxonomy, local constraints | Use before company/product pages for executable behavior. |
| Harness scripts | `.claude/scripts/**` | Validation, catalog, knowledge search, flow wrappers | Script behavior is checked by reading and running scripts. |
| Skills | `.claude/skills/**/SKILL.md` and skill references | Agent workflow and command contract | Skill instructions are context-routing rules, not design specs. |
| Run evidence | `designs/*/runs/**`, `.claude/run_artifacts/**` | Tool outcomes, logs, reports, blocked conditions | Time- and configuration-specific. |
| Wiki | `wiki/**` | Curated project knowledge and source digests | Search surface, not automatically canonical over local RTL/tool reports. |

## Current High-Impact Local Facts

| Fact | Evidence path | Design consequence |
|---|---|---|
| HIPI is the only external D2D path. | `idea/gpgpu-chiplets.md` | UCIe/CXL/PCIe/BoW/CHI C2C sources are comparison-only unless the idea document changes. |
| GPGPU RTL is frozen. | `idea/gpgpu-chiplets.md`, `rtl/gpgpu/**` | Integration work belongs in wrappers, adapters, shell logic, harness, and verification. |
| Phase A memory is software-managed and non-coherent. | `idea/gpgpu-chiplets.md` | Coherent cache protocols are vocabulary/background, not Phase A requirements. |
| `DRAM_AXI_VIP` is a functional model. | `rtl/dram/DRAM_AXI_VIP.sv` and project notes | HBM/3D DRAM standards inform terminology but not current RTL timing behavior. |
| Cadence behavior is server-version-specific. | `.claude/references/cadence_tool_versions.md` and inventory docs | Public Cadence pages provide product framing; local command behavior requires local evidence. |
| ASAP7 Innovus physical initialization is license-blocked for advanced-node features. | `doc/cadence_harness/innovus_init_design_finding_2026-07-08.md` | Do not claim actual ASAP7 Innovus P&R closure on this server. |

## How to Use External Sources Against Local Authority

| External source says | Required local check before using it |
|---|---|
| "A tool supports a capability." | Confirm installed tool/version and local license availability. |
| "A protocol has a field/order/constraint." | Check the project actually instantiates that protocol or has a wrapper contract for it. |
| "A community project uses a style or pattern." | Check it does not conflict with Babel style, phase scope, or frozen RTL boundary. |
| "A paper reports performance/power/area." | Treat as model/background unless reproduced in local flow. |
| "A standard defines compliance behavior." | Require local implementation evidence and review artifacts before claiming compliance. |

## Search Keywords

`local authority`, `frozen RTL`, `HIPI only`, `DRAM_AXI_VIP`, `Chiplet_Server`, `Cadence inventory`, `ASAP7 assets`, `advanced-node license`, `wrapper boundary`, `source quality`.

