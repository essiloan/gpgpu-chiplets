---
title: Retrieval Log for Physical Design Enterprise Wiki Expansion
type: retrieval-log
status: reviewed
scope: Babel/cadence_harness wiki/physical-design expansion
source_links:
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
  - "https://openroad.readthedocs.io/"
  - "https://si2.org/lef-def-downloads/"
  - "https://www.tsmc.com/english/dedicatedFoundry/technology/3DFabric"
  - "https://eps.ieee.org/technology/heterogeneous-integration-roadmap.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [retrieval, physical-design]
topic_tags:
  - "area/physical-design"
  - "concept/retrieval-log"
  - "concept/provenance"
confidence: high
---

# Retrieval Log for Physical Design Enterprise Wiki Expansion

```yaml
retrieval_log:
  task: "Expand wiki/physical-design with enterprise-grade physical-design stage contracts while preserving current harness boundaries."
  date: "2026-07-09"
  local_context_checked:
    - ".claude/skills/bb-invoke-innovus/SKILL.md"
    - ".claude/references/cadence_flow_overview.md"
    - ".claude/references/cadence_tool_versions.md"
    - ".claude/references/chiplet_server_cadence_inventory.md"
    - ".claude/references/asap7_cadence_assets.md"
    - ".claude/references/asap7_cadence_corners.md"
    - "doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
    - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
    - "wiki/physical-design existing Markdown files"
  web_queries:
    - "Cadence Innovus Implementation System official floorplanning routing ccopt NanoRoute"
    - "Cadence Tempus Timing Signoff Solution official static timing analysis MMMC"
    - "Cadence Quantus Extraction Solution official SPEF parasitic extraction"
    - "Cadence Voltus IC Power Integrity Solution official IR drop EM"
    - "Cadence Pegasus Verification System official DRC LVS physical verification signoff"
    - "OpenROAD documentation floorplan PDN CTS global route detailed route parasitics static timing"
    - "ASAP7 predictive PDK GitHub The OpenROAD Project README"
    - "Si2 LEF DEF reference manual official specification"
    - "IEEE 1801 UPF standard power intent official"
    - "TSMC 3DFabric CoWoS SoIC official 3D IC integration"
    - "Heterogeneous Integration Roadmap official thermal power delivery chiplets"
  sources_checked:
    - title: "Cadence Innovus Implementation System"
      type: "official vendor page"
      status: "used"
      reason: "Role vocabulary for floorplan/place/route/implementation."
    - title: "Cadence Tempus Timing Signoff Solution"
      type: "official vendor page"
      status: "used"
      reason: "STA/MMMC signoff role context; local standalone Tempus remains unavailable."
    - title: "Cadence Quantus Extraction Solution"
      type: "official vendor page"
      status: "used"
      reason: "Extraction/SPEF role context; local flow uses Innovus wrapper."
    - title: "Cadence Voltus IC Power Integrity Solution"
      type: "official vendor page"
      status: "used"
      reason: "IR/EM/power integrity terminology; local standalone Voltus unavailable."
    - title: "Cadence Pegasus Verification System"
      type: "official vendor page"
      status: "used"
      reason: "Physical verification role and signoff boundary."
    - title: "OpenROAD documentation"
      type: "community project documentation"
      status: "used"
      reason: "Open implementation stage vocabulary for floorplan, PDN, CTS, routing and RCX."
    - title: "Si2 LEF/DEF downloads"
      type: "standards/format organization page"
      status: "used"
      reason: "LEF/DEF interchange-format authority."
    - title: "TSMC 3DFabric"
      type: "official foundry technology page"
      status: "used"
      reason: "3D integration concern discovery, not project signoff."
    - title: "Heterogeneous Integration Roadmap"
      type: "industry roadmap"
      status: "used"
      reason: "Chiplet package, thermal and PDN concern discovery."
  rejected_or_limited:
    - "Search snippets and SEO pages were not used as technical authority."
    - "Customer-gated Cadence manuals were not accessed; public pages plus local skill docs were used."
    - "Full IEEE 1801 normative text was not quoted; UPF was used as a power-intent category reference only."
  gaps:
    - "No new Innovus PD run was performed."
    - "The known ASAP7 Innovus advanced-node license blocker remains."
    - "No foundry DRC/LVS/PEX deck evidence was checked."
    - "No package SI/PI/thermal solver evidence was checked."
```

