---
title: "Retrieval Log: Coding Style Enterprise Expansion"
type: reading-log
status: reviewed
source_links:
  - "local:retrieval_logs/2026-07-09-codingstyle-enterprise-expansion.md"
  - "local:wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md"
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/coding-style, concept/retrieval-log]
confidence: high
date_read: 2026-07-09
---

# Retrieval Log: Coding Style Enterprise Expansion

```yaml
retrieval_log:
  task: "Reorganize wiki/cbb, wiki/codingstyle, wiki/protocols root Markdown files and expand wiki/codingstyle with enterprise-grade RTL/DV coding style notes."
  date: "2026-07-09"
  local_existing_notes_checked:
    - "wiki/codingstyle/systemverilog/systemverilog-style-guide.md"
    - "wiki/codingstyle/verilog/freescale-verilog-hdl-coding-standard.md"
    - "wiki/cbb/wrappers/cbb-parameterization-interface-style-contract.md"
    - "wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md"
    - "wiki/cbb/clock-reset/clock-gate.md"
    - "wiki/cbb/sync/2ff-sync.md"
  web_queries:
    - "lowRISC Verilog SystemVerilog style guide official"
    - "OpenTitan hardware style guide SystemVerilog coding style official"
    - "CHIPS Alliance Verible SystemVerilog style lint rules documentation"
    - "IEEE SystemVerilog 1800 standard official Accellera SystemVerilog"
    - "Accellera UVM 1800.2 standard official download"
  sources_checked:
    - title: "IEEE 1800 SystemVerilog standard entry"
      type: "standard"
      status: "used"
      reason: "Language authority for SystemVerilog syntax/semantics; cited as standard entry rather than copied."
    - title: "Accellera UVM standard downloads"
      type: "standard"
      status: "used"
      reason: "Methodology standard source for UVM/DV style boundaries."
    - title: "lowRISC Verilog Coding Style Guide"
      type: "open silicon project guide"
      status: "used"
      reason: "Primary practical style guide for synthesizable SystemVerilog RTL."
    - title: "lowRISC DV Coding Style Guide"
      type: "open silicon project guide"
      status: "used"
      reason: "Primary practical style guide for SystemVerilog DV/UVM structure."
    - title: "OpenTitan style guides and hardware methodology"
      type: "open silicon project documentation"
      status: "used"
      reason: "Project-grade RTL/DV/lint/formal methodology reference."
    - title: "CHIPS Alliance Verible lint documentation"
      type: "tool documentation"
      status: "used"
      reason: "Tool-enforced lint and CI policy reference."
    - title: "Existing Freescale HDL coding standard note"
      type: "legacy corporate standard"
      status: "background"
      reason: "Useful historical style context; not the newest local source of truth."
    - title: "Existing SystemVerilog.io style guide note"
      type: "community/tutorial style guide"
      status: "background"
      reason: "Useful readability guidance; lower authority than lowRISC/OpenTitan/standards/tool docs."
  gaps:
    - "No checked-in Verible rule profile exists yet."
    - "No Cadence lint rule mapping table exists yet."
    - "No style autoformatter configuration is recorded yet."
```
