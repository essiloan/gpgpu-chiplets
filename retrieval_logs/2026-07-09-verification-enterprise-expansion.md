---
title: Retrieval Log for Verification Enterprise Wiki Expansion
type: reading-log
status: reviewed
source_links:
  - "local:wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, formal, cdc]
topic_tags: [area/verification, concept/provenance, concept/retrieval-log]
confidence: high
---

# Retrieval Log for Verification Enterprise Wiki Expansion

```yaml
retrieval_log:
  task: "Expand wiki/verification for Babel cadence_harness and retire cocotb in favor of Verilator+C++."
  date: "2026-07-09"
  local_sources_checked:
    - ".claude/agents/bba-guru-verification.md"
    - ".claude/skills/bb-invoke-xcelium/SKILL.md"
    - ".claude/skills/bb-invoke-verilator/SKILL.md"
    - ".claude/skills/bb-generate-tb/SKILL.md"
    - ".claude/skills/bb-collect-coverage/SKILL.md"
    - ".claude/skills/bb-check-cdc/SKILL.md"
    - ".claude/skills/bb-check-lint/SKILL.md"
    - "doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
    - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
    - "wiki/interfaces/verification/interface-assertion-scoreboard-and-coverage-contract.md"
    - "wiki/design-patterns/verification-driven/architecture-risk-coverage-and-fault-injection-pattern.md"
    - "wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md"
  web_queries:
    - "Verilator official documentation coverage C++ testbench verilator_coverage"
    - "Cadence Xcelium simulator official coverage product page"
    - "Cadence JasperGold formal verification official static verification CDC app product page"
    - "OpenTitan DV methodology coverage scoreboard assertions official documentation"
    - "IEEE 1800 SystemVerilog standard official IEEE 1800-2023"
    - "IEEE 1800.2 UVM standard official IEEE 1800.2"
    - "Accellera UCIS Unified Coverage Interoperability Standard official"
    - "Accellera Clock Domain Crossing CDC standard official download"
    - "Arm AMBA AXI4 protocol specification official IHI 0022 latest"
    - "Verible lint official documentation SystemVerilog style guide"
    - "slang SystemVerilog compiler official documentation lint-only"
  sources_used:
    - title: "IEEE Std 1800 SystemVerilog"
      type: "standard"
      status: "used"
      reason: "SystemVerilog, SVA and coverage language anchor."
    - title: "IEEE Std 1800.2 / Accellera UVM"
      type: "standard"
      status: "used"
      reason: "UVM reference boundary and escalation criteria."
    - title: "Accellera UCIS"
      type: "standard"
      status: "used"
      reason: "Coverage interoperability concept; supports fail-closed coverage parsing policy."
    - title: "Accellera CDC/RDC"
      type: "standard"
      status: "used"
      reason: "CDC/RDC methodology and waiver contract framing."
    - title: "Cadence Xcelium"
      type: "company-official"
      status: "used"
      reason: "Full SystemVerilog simulation and coverage product role."
    - title: "Cadence Jasper formal/static verification"
      type: "company-official"
      status: "used"
      reason: "Formal, static, CDC and lint product role."
    - title: "Verilator official documentation"
      type: "project-official"
      status: "used"
      reason: "C++ model execution and coverage flow for IMC-free path."
    - title: "OpenTitan DV methodology"
      type: "high-quality-community"
      status: "used"
      reason: "Practical verification plan, scoreboard and coverage discipline."
    - title: "Arm AMBA AXI official documentation"
      type: "company-official"
      status: "used"
      reason: "AXI protocol terminology and assertion/scoreboard risk categories."
  gaps:
    - "No proprietary Cadence manual text was copied into the wiki."
    - "No new EDA run was performed in this documentation pass."
    - "Historical cocotb example-design artifacts remain outside wiki/verification and were not deleted."
```

