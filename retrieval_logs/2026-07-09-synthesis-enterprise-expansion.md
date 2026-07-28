---
title: "Retrieval Log: Synthesis Enterprise Expansion 2026-07-09"
type: retrieval-log
status: reviewed
scope: Babel/cadence_harness wiki/synthesis expansion
source_links:
  - "local:wiki/synthesis/source-digests/synthesis-enterprise-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, timing, verification, physical-design]
topic_tags:
  - "area/eda-tools"
  - "concept/retrieval-log"
  - "concept/synthesis"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Retrieval Log: Synthesis Enterprise Expansion 2026-07-09

```yaml
retrieval_log:
  task: "Expand wiki/synthesis for Babel/cadence_harness gpgpu_chiplets with enterprise-grade synthesis, SDC, QoR, LEC/CDC/RDC and handoff notes."
  date: "2026-07-09"
  local_queries:
    - "find wiki/synthesis -type f -name '*.md'"
    - "grep -RInE 'Genus|synth|synthesis|SDC|timing|clock gating|retiming|ASAP7' doc/cadence_harness .claude/references wiki/pdk wiki/physical-design"
    - "sed -n on .claude/agents/bba-guru-synthesis.md"
    - "sed -n on .claude/skills/bb-invoke-genus/SKILL.md"
    - "sed -n on .claude/skills/bb-create-sdc/SKILL.md"
    - "sed -n on .claude/references/asap7_cadence_corners.md"
  web_queries:
    - "Cadence Genus Synthesis Solution official"
    - "Cadence Conformal Equivalence Checker official"
    - "Cadence Joules RTL Power Solution official"
    - "Cadence Tempus Timing Signoff Solution official"
    - "IEEE 1801 UPF standard low power design official"
    - "IEEE 1800 SystemVerilog standard official"
    - "OpenROAD documentation synthesis timing optimization resizer official"
    - "OpenROAD automatic clock gating official documentation"
    - "OpenSTA SDC static timing analyzer official GitHub"
    - "Yosys official documentation synthesis manual"
    - "Synopsys Design Compiler NXT official synthesis"
    - "Synopsys Formality Equivalence Checking official"
    - "Synopsys PrimeTime static timing analysis official"
  sources_checked:
    - title: "Babel bba-guru-synthesis agent"
      type: "internal-doc"
      status: "used"
      reason: "Defines local synthesis stage, gates, artifacts and ownership."
    - title: "bb-invoke-genus skill"
      type: "internal-doc"
      status: "used"
      reason: "Defines executable Genus flow and output contract."
    - title: "bb-create-sdc skill"
      type: "internal-doc"
      status: "used"
      reason: "Defines MAS-driven SDC generation and validation."
    - title: "ASAP7 Cadence corners"
      type: "internal-doc"
      status: "used"
      reason: "Defines canonical corner names and stage usage."
    - title: "Cadence Genus Synthesis Solution"
      type: "vendor-official"
      status: "used"
      reason: "Public vendor source for Genus role; command syntax kept local."
    - title: "Cadence Conformal Equivalence Checker"
      type: "vendor-official"
      status: "used"
      reason: "Public vendor source for LEC role."
    - title: "Cadence Joules RTL Power Solution"
      type: "vendor-official"
      status: "used"
      reason: "Public vendor source for RTL/power evidence role."
    - title: "Cadence Tempus Timing Signoff Solution"
      type: "vendor-official"
      status: "used"
      reason: "Public vendor source for STA/timing role."
    - title: "IEEE 1801"
      type: "standard"
      status: "used"
      reason: "Power intent / UPF context; not a Phase A adoption claim."
    - title: "IEEE 1800"
      type: "standard"
      status: "used"
      reason: "SystemVerilog language context."
    - title: "OpenROAD Resizer and Clock Gating docs"
      type: "community-official"
      status: "used"
      reason: "Open-source implementation references for optimization and clock gating concepts."
    - title: "OpenSTA"
      type: "community-official"
      status: "used"
      reason: "Open-source STA/SDC reference; not Cadence command truth."
    - title: "Yosys and ABC"
      type: "community-official"
      status: "used"
      reason: "Open synthesis/optimization references for conceptual cross-check."
    - title: "Synopsys DC/Formality/PrimeTime"
      type: "vendor-official"
      status: "background"
      reason: "Cross-vendor terminology for synthesis, equivalence and STA; not used for Cadence syntax."
  rejected_or_limited:
    - "Informal SDC tutorials and forum posts: rejected as authority, useful only as search leads."
    - "FPGA constraints documentation: limited to conceptual SDC patterns, not ASIC signoff policy."
    - "Vendor PPA marketing claims: not used as local QoR evidence."
  gaps:
    - "Authorized Cadence manuals were not imported; public pages and local harness docs were used."
    - "No real full gpgpu_chiplets Genus wrapper report exists in this task; notes define evidence requirements."
    - "Standalone Tempus/Joules availability was not changed; existing harness caveats remain."
```

