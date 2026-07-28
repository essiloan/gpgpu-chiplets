---
title: Architecture Requirements and Traceability Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "url:https://www.iso.org/standard/74393.html"
  - "url:https://opentitan.org/book/doc/project_governance/checklist/index.html"
  - "url:https://opentitan.org/book/doc/project_governance/development_stages.html"
  - "local:wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md"
  - "local:wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md"
  - "local:wiki/verification/testbench-patterns/architecture-to-verification-traceability.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, verification, signoff]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/requirements"
  - "concept/traceability"
  - "concept/glossary"
confidence: high
---

# Architecture Requirements and Traceability Terms

This glossary defines governance terms for design reviews, requirement extraction and architecture-to-verification closure.

## Governance Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| stakeholder | interested party | Person or role with concerns affected by architecture. | Includes RTL, DV, physical, tool/harness and system users. | Only final customer. |
| concern | architecture concern | Topic a stakeholder needs addressed, such as latency, reset safety or debug access. | Drives viewpoints and requirements. | Implementation task. |
| viewpoint | architecture viewpoint | Template for describing architecture from a stakeholder concern. | Used to structure enterprise architecture notes. | Single diagram. |
| view | architecture view | Actual architecture description produced under a viewpoint. | A traffic matrix or reset architecture note is a view. | Personal opinion. |
| requirement | shall/constraint | Traceable statement of needed behavior, interface, quality or constraint. | Should include source, rationale, verification and status. | Suggestion. |
| derived requirement | allocated requirement | Requirement inferred from higher-level need or design decision. | Must be marked as derived and traced back. | New unsupported policy. |
| assumption | assumed condition | Condition accepted without current proof for planning or analysis. | Keep visible until verified or replaced. | Requirement. |
| constraint | imposed limit | Non-negotiable boundary from source, tool, IP, package, schedule or architecture. | Frozen GPGPU core and frozen DRAM VIP are constraints. | Preference. |
| decision record | ADR, architecture decision | Documented choice with options, rationale and consequences. | Use when evidence collection leads to a project decision. | Retrieval log. |
| traceability | requirements trace | Linkage from source to requirement to design to verification/signoff evidence. | Required for enterprise-level harness learning mode. | Backlink only. |
| phase gate | review gate | Checkpoint before moving design maturity stage. | Local plan maps architecture, RTL, verification and physical gates. | Git branch. |
| evidence | proof artifact | Source, report, test, assertion, review or analysis supporting a claim. | Must be cited near design-critical claims. | Confidence statement. |
| acceptance criteria | done criteria | Conditions for accepting a requirement or work item. | Should map to tests, inspections or reports. | User story title. |
| risk | uncertain negative outcome | Potential failure with likelihood/impact and mitigation. | Capture for package, reset, protocol, signoff and security gaps. | Known bug. |
| open question | unresolved issue | Explicit unknown that affects confidence or next work. | Keep in notes until resolved. | TODO without context. |

## Project Guardrails

- Do not convert a source recommendation into a requirement without stating the reason.
- Do not remove an assumption just because implementation has started.
- Architecture notes should include verification or validation needs when claims affect behavior.
- Phase gates must name concrete artifacts, not only subjective review completion.

## Read Next

| topic | local note |
|---|---|
| governance and viewpoints | `wiki/design-patterns/chiplet/enterprise-architecture-governance-and-viewpoints.md` |
| requirements and gates | `wiki/design-patterns/chiplet/requirements-traceability-and-architecture-gates.md` |
| verification trace | `wiki/verification/testbench-patterns/architecture-to-verification-traceability.md` |
| architecture handoff | `wiki/physical-design/signoff-checklists/architecture-to-physical-handoff-checklist.md` |
