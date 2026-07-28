---
title: "Retrieval Log: ASAP7 Enterprise Wiki Expansion"
type: reading-log
status: reviewed
source_link: "wiki/pdk/asap7"
date_read: 2026-07-09
---

# Retrieval Log: ASAP7 Enterprise Wiki Expansion

```yaml
retrieval_log:
  task: "Enrich wiki/pdk/asap7 with enterprise-grade ASAP7 PDK design, flow, and claim-control documentation"
  date: "2026-07-09"
  local_remote_queries:
    - "find wiki/pdk/asap7 -type f -name '*.md'"
    - "find ~/PDK/asap7 -maxdepth 4 for README/PDF/TXT documentation"
    - "sed -n on .claude/references/asap7_cadence_assets.md"
    - "sed -n on .claude/references/asap7_cadence_corners.md"
    - "pdftotext -layout asap7_drm_201207a.pdf"
    - "pdftotext -layout mej_paper_asap7.pdf"
    - "find asap7sc7p5t_28 for LEF/GDS/Verilog/CDL/Liberty/QRC counts"
    - "find asap7_pdk_r1p7/calibre for rule/runset files"
  web_queries:
    - "ASAP7 PDK The OpenROAD Project asap7 GitHub README"
    - "ASAP7 A 7-nm FinFET predictive process design kit DOI"
    - "ASAP7 predictive design kit development and cell design technology co-optimization ICCAD 2017"
    - "OpenROAD-flow-scripts ASAP7 platform"
    - "Cadence Genus Synthesis Solution official"
    - "Cadence Innovus Implementation System official"
  sources_checked:
    - title: "Chiplet_Server /home/s8/PDK/asap7 README"
      type: "local repository README"
      status: "used"
      reason: "PDK version, 7.5T library version, license, citation guidance"
    - title: "ASAP7 DRM asap7_drm_201207a.pdf"
      type: "local standard/design-rule manual"
      status: "used"
      reason: "Layer/rule family structure and exact source references"
    - title: "ASAP7 Calibre Usage Instructions"
      type: "local PDK usage note"
      status: "used"
      reason: "Calibre deck availability boundary and DRC/LVS/xACT rule path expectations"
    - title: "Babel ASAP7 Cadence Assets"
      type: "local harness reference"
      status: "used"
      reason: "Executable path, file, QRC, StreamOut and asset binding"
    - title: "Babel ASAP7 Cadence Corners"
      type: "local harness reference"
      status: "used"
      reason: "Canonical SS/TT/FF corner policy and typ03 QRC reuse statement"
    - title: "ASAP7 GitHub repository"
      type: "public repository"
      status: "used"
      reason: "Public version, license, citation, ASU deck pointer"
    - title: "ASAP7 Microelectronics Journal paper"
      type: "peer-reviewed paper"
      status: "used"
      reason: "Predictive academic PDK scope and no-specific-foundry boundary"
    - title: "ASAP7 ICCAD 2017 cell-library paper"
      type: "peer-reviewed paper"
      status: "used"
      reason: "7.5-track cell library and DTCO context"
    - title: "OpenROAD-flow-scripts ASAP7 platform"
      type: "community repository"
      status: "used as cross-reference"
      reason: "Community ASAP7 platform conventions; not executable authority for Cadence harness"
    - title: "Cadence Genus and Innovus official pages"
      type: "company official"
      status: "used as product context"
      reason: "Tool role vocabulary; local inventory remains execution authority"
  gaps:
    - "No full RTL-to-GDS run was performed during this documentation pass."
    - "No real Calibre rule deck or Calibre executable was validated."
    - "No foundry production PDK or manufacturing signoff source exists in the checked evidence."
    - "Exact DRM numerical rule tables were not copied into wiki notes; use original DRM for exact values."
```

