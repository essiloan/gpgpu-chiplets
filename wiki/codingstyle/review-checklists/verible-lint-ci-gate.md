---
title: Verible Lint and CI Gate Policy
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/review-checklists/verible-lint-ci-gate.md"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "url:https://github.com/chipsalliance/verible"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags: [area/digital-ic-design, area/rtl, concept/lint, concept/ci]
confidence: high
---

# Verible Lint and CI Gate Policy

## Purpose

Verible is a CHIPS Alliance SystemVerilog tooling project. This note defines how its lint philosophy should be used in the local harness even when the final Cadence lint gate is JasperGold/Xcelium.

## Role in the Flow

| stage | role |
|---|---|
| local authoring | Fast style feedback and formatting/lint hints. |
| generated RTL review | Detect obvious style and structural issues before expensive EDA runs. |
| CI precheck | Optional license-free gate before Cadence lint. |
| final signoff | Not sufficient alone; use Cadence/Jasper/Xcelium and synthesis/formal gates. |

## Rule Profile Policy

- Use a project rule file instead of ad hoc command-line waivers.
- Start with syntax, no implicit nets, procedural block style, naming, and line hygiene.
- Treat generated code and imported frozen IP differently.
- Do not apply autoformatting to frozen RTL trees unless ownership agrees.
- Waivers must be path-scoped and rule-scoped.

## Waiver Policy

Every lint waiver should include:

- rule name;
- file or instance scope;
- reason;
- source contract or bug link;
- owner and review date;
- expiration or recheck condition when possible.

## Severity Guidance

| finding class | default severity |
|---|---|
| syntax or parse failure | block |
| implicit net | block |
| unintended latch | block |
| multiple procedural drivers | block |
| width truncation/extension without cast | high |
| missing reset on control flop | high unless justified |
| naming/format issue | medium or low |
| imported frozen IP style deviation | waive or exclude with provenance |

## GPGPU Chiplet Guidance

Use Verible-like checks for new wrapper/CBB RTL. Do not let a style linter force churn in the frozen GPGPU core. For final harness gates, mirror important Verible findings into Jasper/Xcelium lint policy where practical.

## Open Work

- Add a checked-in `.rules.verible_lint` profile after the first generated wrapper RTL exists.
- Add a mapping table from Verible rules to Jasper/Xcelium lint classes.
