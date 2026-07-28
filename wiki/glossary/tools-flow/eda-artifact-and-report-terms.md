---
title: EDA Artifact and Report Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:.claude/references/knowledge_source_policy.md"
  - "local:.claude/references/cadence_tool_versions.md"
  - "local:.claude/references/asap7_cadence_assets.md"
  - "local:wiki/codingstyle/review-checklists/verible-lint-ci-gate.md"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "url:https://openroad.readthedocs.io/en/latest/main/src/sta/README.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "rtl"
  - "verification"
  - "synthesis"
  - "physical-design"
  - "signoff"
topic_tags:
  - "area/eda-tools"
  - "area/digital-ic-design"
  - "concept/harness"
  - "concept/reports"
  - "concept/glossary"
confidence: high
---

# EDA Artifact and Report Terms

This glossary helps agents interpret harness outputs and avoid mixing source files, generated collateral and signoff evidence.

## Artifact Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| source registry | provenance registry | YAML inventory of durable sources and notes used by the local knowledge system. | `.claude/references/source_registry.yaml` must reference glossary docs after expansion. | Generated catalog. |
| catalog | knowledge catalog | Generated Markdown/JSON index of local knowledge entries. | Rebuilt by `build_knowledge_catalog.py`. | Source of truth. |
| frontmatter | YAML metadata | Metadata block at top of Markdown files. | Required for wiki validation and retrieval quality. | Document body. |
| retrieval log | search log | Record of queries, sources checked, decisions and gaps. | Required for reproducible external-source curation. | Bibliography alone. |
| generated collateral | generated files | Deterministically produced artifacts from scripts or templates. | CBB manifests, binds and waiver templates can be regenerated. | Hand-authored source note. |
| manifest | inventory file | Structured list of modules, files, sources or generated assets. | Used by CBB reuse and flow scripts. | Source registry unless it tracks knowledge provenance. |
| filelist | RTL file list | Ordered list of design files for simulator/linter/synthesis. | Must match actual RTL scope. | Source registry. |
| lint report | static style/bug report | Tool output for syntax/style/structural issues. | Verible/slang/verilator results are quality gates. | Functional simulation result. |
| CDC report | crossing report | Static analysis output identifying clock-domain crossings and waiver status. | Must be reviewed with CBB and wrapper rules. | STA report. |
| RDC report | reset crossing report | Static analysis output identifying reset-domain hazards. | Needed for reset-release and reset-during-outstanding review. | CDC report only. |
| STA report | timing report | Static timing results including paths, slack and constraints. | Must name mode/corner and inputs. | Simulation log. |
| synthesis report | synth report | Area/timing/cell mapping output from logic synthesis. | Supports physical feasibility, not final signoff alone. | RTL lint. |
| waiver file | exception file | Structured record suppressing or qualifying tool findings. | Must include narrow scope and rationale. | Deleting a finding. |
| baseline | known reference result | Result used for comparison across changes. | Useful for regression trend and QoR tracking. | Requirement. |
| regression | repeated automated test suite | Batch of tests/checks used to detect changes. | Passing status must list included checks. | Single smoke run. |
| smoke test | quick sanity check | Small fast check for basic breakage. | Useful early, insufficient for signoff claims. | Full regression. |

## Project Guardrails

- Report names are not evidence unless the command, version, inputs and status are visible.
- Generated files should be reproducible from scripts; avoid hand-editing generated outputs.
- Waivers must be more specific than the entire project or directory when possible.
- A catalog entry proves discoverability, not technical correctness.

## Read Next

| topic | local artifact |
|---|---|
| knowledge source policy | `.claude/references/knowledge_source_policy.md` |
| catalog script | `.claude/scripts/knowledge/build_knowledge_catalog.py` |
| wiki validation | `.claude/scripts/knowledge/validate_wiki_frontmatter.py` |
| source registry validation | `.claude/scripts/knowledge/validate_source_registry.py` |
| Verible CI gate | `wiki/codingstyle/review-checklists/verible-lint-ci-gate.md` |
