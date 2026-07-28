---
title: Retrieval Log for Cadence Tools Enterprise Wiki Expansion
type: retrieval-log
status: reviewed
date_read: 2026-07-09
source_link: "local:/home/s8/Babel/wiki/tools/cadence"
created: 2026-07-09
updated: 2026-07-09
---

# Retrieval Log for Cadence Tools Enterprise Wiki Expansion

```yaml
retrieval_log:
  task: "Expand wiki/tools/cadence with enterprise-grade Cadence tool architecture, contracts and evidence notes"
  date: "2026-07-09"
  local_queries:
    - "find wiki/tools/cadence -type f -name '*.md'"
    - "read .claude/references/cadence_flow_overview.md"
    - "read .claude/references/cadence_tool_versions.md"
    - "read .claude/references/chiplet_server_cadence_inventory.md"
    - "read .claude/skills/bb-invoke-{genus,innovus,xcelium,conformal,jaspergold,tempus,voltus,quantus}/SKILL.md"
    - "read .claude/skills/bb-invoke-physverify/SKILL.md"
    - "read .claude/skills/bb-collect-coverage/SKILL.md"
    - "read designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  web_queries:
    - "Cadence Genus Synthesis Solution official"
    - "Cadence Innovus Implementation System official"
    - "Cadence Xcelium Logic Simulator official"
    - "Cadence Conformal Technologies official"
    - "Cadence Jasper Formal Verification Platform official"
    - "Cadence Tempus Timing Signoff Solution official"
    - "Cadence Voltus IC Power Integrity Solution official"
    - "Cadence Quantus Extraction Solution official"
    - "Cadence Pegasus Verification System official"
    - "IEEE 1800 SystemVerilog official"
    - "IEEE 1801 UPF official"
    - "Si2 LEF DEF official"
    - "IEEE 1497 Standard Delay Format official"
  sources_checked:
    - title: "Chiplet_Server Cadence inventory"
      type: "local measurement"
      status: "used"
      reason: "Authoritative for installed tools, missing standalone tools, command names and live caveats."
    - title: "Cadence tool versions local reference"
      type: "local reference"
      status: "used"
      reason: "Canonical version and wrapper reference for cadence_harness."
    - title: "bb-invoke-* and bb-check-* skill files"
      type: "local executable contract"
      status: "used"
      reason: "Defines input arguments, output contracts, phase model and failure sentinels."
    - title: "Cadence official product pages"
      type: "official vendor web"
      status: "used"
      reason: "Establish product-role context for Genus, Innovus, Xcelium, Conformal, JasperGold, Tempus, Voltus, Quantus and Pegasus."
    - title: "IEEE 1800 / IEEE 1801 / IEEE 1497 / Si2 format references"
      type: "standard or standards-body web"
      status: "used"
      reason: "Establish standard artifact families and avoid treating Cadence logs as the only source of data semantics."
  gaps:
    - "Detailed Cadence command manuals are often gated behind Cadence Support and were not copied."
    - "No new live Cadence EDA run was executed during this documentation pass."
    - "Standalone Tempus, Voltus, Pegasus and IMC remain missing according to the earlier local inventory; re-probe before changing those claims."
```

## Inclusion Criteria

- Prefer local executable contracts for command details.
- Prefer Cadence official pages for product role.
- Prefer standards bodies or format owners for artifact semantics.
- Reject unsupported web snippets and SEO summaries.

## Output

This retrieval pass produced a source map, cross-tool flow/governance notes, per-tool contracts and support planning documentation under `wiki/tools/cadence`, `doc/cadence_harness` and `retrieval_logs`.

