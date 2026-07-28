---
title: Cadence Agent Retrieval and Local Learning Guide
type: design-note
status: reviewed
scope: Babel/cadence_harness local learning for Cadence tool knowledge
source_links:
  - "local:/home/s8/Babel/.claude/references/harness_architecture.md"
  - "local:/home/s8/Babel/.claude/references/source_registry.yaml"
  - "local:/home/s8/Babel/.claude/skills/bb-search-knowledge/SKILL.md"
  - "local:/home/s8/Babel/wiki/tools/cadence/source-digests/cadence-toolchain-enterprise-source-map-2026-07-09.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, local-learning]
topic_tags: [area/eda-tools, concept/local-learning, concept/retrieval]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Agent Retrieval and Local Learning Guide

## Purpose

Agents should search local Cadence tool knowledge before improvising tool behavior. This guide defines expected queries and source priorities for `wiki/tools/cadence`.

## Query Recipes

| task | local search terms |
|---|---|
| Find current installed tool facts | `Cadence tool versions Chiplet_Server standalone not found` |
| Understand Genus flow | `Genus PLE multi VT synthesis netlist SDF QoR` |
| Understand Innovus flow | `Innovus floorplan place CTS route extract streamOut verify_drc` |
| Resolve Tempus ambiguity | `Tempus Innovus timing standalone upgrade path ENGINE_NOT_FOUND` |
| Resolve Voltus ambiguity | `Voltus Innovus rail-analysis analyze_rail report_power_rail_results` |
| Check Quantus path | `Quantus QRC extractRC Innovus wrapper SPEF qrcTechFile` |
| Check coverage status | `Xcelium cov_work IMC_NOT_FOUND coverage fail closed` |
| Check physical verification limits | `PhysVerify Pegasus Innovus verify_drc connectivity not foundry LVS` |
| Classify failures | `Cadence failure taxonomy license version mismatch LEC CDC DRC` |

## Retrieval Order

1. Search `wiki/tools/cadence/**` for the tool role and current claim boundary.
2. Search `.claude/references/cadence_tool_versions.md` and `chiplet_server_cadence_inventory.md` for executable facts.
3. Search the relevant `.claude/skills/*/SKILL.md` for argument and output contracts.
4. Search tool-specific `Gotcha/` and `references/` files for command pitfalls.
5. Use external Cadence official documentation only to confirm product role or update a non-local conceptual note.

## Answer Pattern

When answering a Cadence tool question, state:

- current harness engine;
- local version or missing-tool status;
- canonical input and output artifacts;
- blocking evidence;
- known fallback or upgrade path;
- whether the claim is local fact, official product role, or agent inference.

## Drift Control

Do not rewrite old tool facts from memory. If a page says a standalone tool is missing, update it only after:

- live `command -v` probe;
- version probe;
- minimal smoke run or command-help probe;
- skill and parser update;
- source registry update.

