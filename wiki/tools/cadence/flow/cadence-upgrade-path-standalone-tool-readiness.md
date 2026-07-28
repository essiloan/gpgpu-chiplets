---
title: Cadence Standalone Tool Upgrade Path Readiness
type: design-note
status: reviewed
scope: Babel/cadence_harness standalone Cadence upgrade paths
source_links:
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/voltus-ic-power-integrity-solution.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/pegasus-verification-system.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/quantus-extraction-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, upgrade]
topic_tags: [area/eda-tools, concept/upgrade-path, concept/signoff]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Standalone Tool Upgrade Path Readiness

## Decision

Some Cadence products are documented as the enterprise signoff or analysis engine, but are not currently installed as standalone runnable tools on `Chiplet_Server`. The harness must preserve clean upgrade seams while keeping current claims honest.

## Current Upgrade Matrix

| capability | current engine | standalone target | readiness gate |
|---|---|---|---|
| Signoff STA | Innovus integrated timing | Tempus | `tempus -version` resolves, skill `engine=tempus` passes smoke run, MMMC recipe matches current views. |
| Power/IR/EM | Innovus rail-analysis | Voltus | `voltus -version` resolves, activity/SPEF/lib read path validated, parser updated. |
| Extraction | Innovus `extractRC`/QRC | standalone Quantus | direct `quantus` wrapper path and library environment validated. |
| Physical DRC/LVS | Innovus verify_* plus Conformal LEC | Pegasus or Calibre | deck binary, rule decks, layer maps and GDS-level report parser validated. |
| Coverage reporting | fail-closed IMC path | IMC or Verisium/vManager path | `imc` resolves and coverage report parser passes fixture. |

## Upgrade Acceptance Checklist

- Live binary path and version recorded in `.claude/references/cadence_tool_versions.md`.
- Skill version check updated.
- Rendered script smoke-tested without design mutation.
- Parser fixture added for the new native report shape.
- Source registry updated with the new evidence source.
- Wiki pages changed from "upgrade path" to "current path" only after validation.

## What Not To Do

- Do not rename a current fallback skill simply because a standalone product exists in marketing material.
- Do not claim foundry signoff without foundry/PDK deck evidence.
- Do not delete current Innovus fallback documentation when adding a standalone path.
- Do not require users to manually patch logs; update parser contracts instead.

## GPGPU-Chiplet Implication

Standalone signoff upgrades improve evidence quality, but do not change the architecture authority. Frozen GPGPU/DRAM core boundaries, HIPI-only external path and wrapper-only integration remain unchanged.

