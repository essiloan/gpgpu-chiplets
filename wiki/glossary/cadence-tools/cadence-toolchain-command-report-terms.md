---
title: Cadence Toolchain Command and Report Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/tools/cadence/flow/cadence-toolchain-stage-map-and-ownership.md"
  - "local:wiki/tools/cadence/flow/cadence-render-run-parse-skill-contract.md"
  - "local:wiki/tools/cadence/flow/cadence-run-directory-and-evidence-contract.md"
  - "local:wiki/tools/cadence/flow/cadence-environment-license-and-version-governance.md"
  - "local:wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
  - "local:.claude/references/cadence_tool_versions.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "rtl"
  - "verification"
  - "synthesis"
  - "lec"
  - "physical-design"
  - "sta"
  - "power"
  - "physverify"
topic_tags:
  - "area/eda-tools"
  - "area/digital-ic-design"
  - "concept/cadence"
  - "concept/reports"
  - "concept/glossary"
confidence: high
---

# Cadence Toolchain Command and Report Terms

This glossary normalizes Cadence toolchain vocabulary used by the harness. It helps agents distinguish tool capability, local installation state, run evidence and claim boundaries.

## Toolchain Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| Xcelium | xrun | Cadence simulator and verification execution environment. | Local simulation/coverage flows use Xcelium where available. | Verilator C++ harness. |
| IMC | integrated metrics center | Cadence coverage analysis/reporting environment. | Used for Xcelium coverage interpretation when present. | Functional coverage model itself. |
| JasperGold | JG | Cadence formal, lint, CDC/RDC and property-checking tool family. | Harness has contracts for formal, CDC and lint use. | Simulation engine. |
| Genus | Genus Synthesis Solution | Cadence logic synthesis tool. | Primary synthesis tool for local ASAP7 flow contracts. | Innovus implementation. |
| Innovus | implementation system | Cadence place-and-route and implementation environment. | Local physical flow is constrained by ASAP7 asset/license reality. | Static timing signoff by itself. |
| Tempus | timing signoff | Cadence STA signoff tool family. | Standalone Tempus may not be on PATH; Innovus timing wrappers may be used where possible. | OpenSTA. |
| Quantus | extraction | Cadence parasitic extraction tool. | Current flow references QRC/SPEF setup but must verify local executable/path availability. | Liberty timing library. |
| Voltus | power integrity | Cadence power/rail analysis tool family. | Standalone Voltus may not be on PATH; Innovus rail-analysis wrappers are local fallback where possible. | Power estimation from Genus. |
| Pegasus | physical verification | Cadence physical verification environment. | Physical verification notes distinguish Pegasus/Innovus/Calibre boundaries. | Verible lint. |
| Conformal | LEC | Cadence logical equivalence checking tool. | Used to compare RTL/netlist after synthesis transforms when available. | SVA proof. |
| command renderer | TCL renderer | Harness script/template that emits tool command files. | Must be deterministic and record inputs. | Manual interactive session. |
| run directory | run artifact dir | Directory containing commands, logs, reports, manifests and outputs for one tool run. | Required evidence boundary for reporting. | Source directory. |
| run manifest | manifest.json | Structured record of tool command, inputs, outputs and status. | Supports reproducible run interpretation. | Generated catalog. |
| log parser | report parser | Script extracting status/failures/metrics from tool logs or reports. | Should fail closed on unknown critical errors. | Human reading only. |
| fail-closed | conservative failure | Policy treating unknown/ambiguous status as failure requiring inspection. | Used for enterprise harness quality gates. | Ignoring warnings. |
| license feature | token, checkout | Tool licensing capability needed to run a feature. | Must be separated from syntax/config errors. | Source-code bug. |
| tool version | release version | Installed release and patch level of a tool. | `.claude/references/cadence_tool_versions.md` is the local version authority. | Marketing product page version. |
| environment setup | cadence_env | Shell setup exporting PATH, license and Python variables. | Use `.claude/scripts/cadence_env.sh` before validation or tool runs. | User shell defaults. |
| standalone tool | direct executable | Tool launched directly, e.g. Tempus or Voltus binary. | Availability may differ from integrated Innovus commands. | Feature available inside another tool. |
| integrated command | in-tool command | Capability exposed inside a host tool such as Innovus timing or rail analysis. | Local fallback for some signoff-like analyses. | Full standalone signoff flow. |
| escalation policy | failure taxonomy | Rule for routing failures to env/license, input, RTL, PDK or tool limitation categories. | Keeps agent reports actionable. | Generic "tool failed" label. |

## Project Guardrails

- Do not infer tool availability from vendor web pages; use local version/path/inventory notes and actual command runs.
- "Report exists" is not enough; command, inputs, exit status and parser result must be present.
- Integrated Innovus analysis is not automatically equivalent to standalone Tempus/Voltus/Quantus/Pegasus signoff.
- License errors must be reported as environment/tool-availability blockers, not design closure evidence.

## Read Next

| question | local note |
|---|---|
| Which Cadence stage owns which checks? | `wiki/tools/cadence/flow/cadence-toolchain-stage-map-and-ownership.md` |
| How are commands rendered and parsed? | `wiki/tools/cadence/flow/cadence-render-run-parse-skill-contract.md` |
| What belongs in a run directory? | `wiki/tools/cadence/flow/cadence-run-directory-and-evidence-contract.md` |
| How are versions and licenses governed? | `wiki/tools/cadence/flow/cadence-environment-license-and-version-governance.md` |
| What are authoritative Cadence sources? | `wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md` |
