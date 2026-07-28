---
title: Cadence Environment License and Version Governance
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence environment governance
source_links:
  - "local:/home/s8/Babel/.claude/scripts/cadence_env.sh"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/doc/cadence_harness/cadence_license_blocks.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, environment]
topic_tags: [area/eda-tools, concept/license, concept/version-governance]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Environment License and Version Governance

## Decision

All Cadence tool invocations must source the harness environment and version-check the target binary before running design work.

```bash
source .claude/scripts/cadence_env.sh
```

License endpoints and token-like variables must not be copied into wiki notes, logs or source registry records.

## Version Truth Table

| tool role | current server truth | governance action |
|---|---|---|
| Genus | installed, 25.12 family | hard version check in `bb-invoke-genus`. |
| Xcelium | installed, 26.03 family | hard version check in `bb-invoke-xcelium`. |
| Innovus | installed, 25.12 family | use site wrapper path, not arbitrary install-tree binary. |
| JasperGold | installed, 2026.03 family | used for formal, CDC and lint paths. |
| Conformal LEC | installed as `lec`, 25.20 family | invoke `lec`, not a guessed `conformal` command. |
| Quantus | direct binary not a supported path | use Innovus `extractRC` wrapper. |
| Tempus | standalone binary not found | default engine is Innovus integrated timing. |
| Voltus | standalone binary not found | default engine is Innovus rail-analysis. |
| IMC | not found | coverage collection fail-closed. |
| Pegasus/Assura | not found | use Innovus in-flow checks only; Pegasus is upgrade path. |

## License Handling

| condition | required behavior |
|---|---|
| License checkout succeeds | Capture non-sensitive success evidence in the native log. |
| License checkout fails | Return explicit license sentinel; do not edit RTL or constraints to compensate. |
| License server variables visible in environment | Do not record them in documentation or source registry. |
| License pressure high | Prefer license-free lint precheck paths where already supported, then run licensed gates only when needed. |

## Environment Drift Detection

Before changing tool facts in wiki pages, re-run or update the live probe equivalent to:

```bash
source .claude/scripts/cadence_env.sh
command -v genus innovus xrun lec jaspergold jg tempus voltus quantus imc pegasus
genus -no_gui -version
innovus -version
xrun -version
lec -version
jaspergold -version
```

Do not publish a new executable claim from a web source alone.

## Review Checklist

- Does the page distinguish "Cadence product capability" from "installed on Chiplet_Server"?
- Does the page avoid license endpoint disclosure?
- Does the skill mention exact binary or wrapper path only when sourced from local inventory?
- Does fallback behavior fail closed where evidence is incomplete?
- Is the local version source dated and traceable?

