---
title: Innovus ASAP7 ADN License and Execution Policy
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness Innovus ASAP7 execution boundary
source_links:
  - "local:/home/s8/Babel/doc/cadence_harness/innovus_init_design_finding_2026-07-08.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-innovus/SKILL.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/soc-implementation-and-floorplanning/innovus-implementation-system.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [physical-design, floorplan, signoff]
topic_tags: [area/physical-design, area/eda-tools, pdk/asap7, concept/license]
confidence: high
---

# Innovus ASAP7 ADN License and Execution Policy

## One-Sentence Rule

On the current `Chiplet_Server`, ASAP7 physical initialization in Innovus is blocked by an
advanced-node license requirement. Agents must fail closed and escalate rather than retrying
or misclassifying the failure as RTL, SDC or floorplan logic.

## Evidence Boundary

Local probe evidence shows:

- Innovus 25.12 is installed and version-resolved.
- Modern Innovus initialization uses a `read_physical`, `read_netlist`, MMMC setup and
  `init_design -setup/-hold` shape in this harness.
- Loading ASAP7 LEF through `read_physical` triggers advanced-node capability errors on this server.
- The issue is environment/license capability, not a correctable wrapper RTL bug.

## Policy Table

| Observation | Agent action |
|---|---|
| `read_physical` reports advanced-node license/capability failure. | Return or preserve `valid:false`, classify as license blocker, escalate user/admin. |
| Tool segfaults immediately after LEF/license messages. | Do not retry blindly; link the license finding and stop PD execution loop. |
| Genus synthesis succeeds but Innovus init fails. | Keep synthesis evidence; do not rewrite architecture or frozen core for a PD license blocker. |
| A user asks for PD docs or planning. | Write research-flow planning and evidence contracts; do not claim closure. |
| A future server adds ADN capability. | Re-run the exact stage and update this note only after live evidence exists. |

## Allowed Statements

- "Innovus is the intended Cadence implementation engine."
- "ASAP7 Innovus execution is currently blocked at LEF/design initialization by a license capability issue."
- "Standalone Tempus, Voltus and Pegasus remain documented upgrade paths unless installed/probed."

## Forbidden Statements

- "PD closure passed on ASAP7."
- "The design is DRC-clean under foundry rules."
- "IR/EM signoff is complete."
- "Timing signoff is complete in standalone Tempus."
- "The failure is caused by GPGPU RTL or SDC without evidence."

## Runbook

```text
1. Parse the Innovus JSON and log.
2. If the license blocker signature appears, classify the report as environment-blocked.
3. Record tool version, LEF path, top module and failing phase.
4. Keep existing Genus/verification evidence intact.
5. Emit a handoff/escalation note requiring server-admin license action or an approved alternate PD engine.
```

## Upgrade Acceptance Criteria

The blocker can be considered resolved only when a future run provides:

- a successful LEF read and design init for the same ASAP7 asset set;
- an Innovus `.enc` or equivalent initialized database;
- a floorplan DEF and log;
- tool/license evidence dated after the environment change.

