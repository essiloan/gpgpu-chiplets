---
title: ASAP7 Calibre Deck and Physical Verification Boundary
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 DRC LVS PEX boundary
source_links:
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/Calibre_Usage_Instructions.txt"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/calibre"
  - "local:/home/s8/Babel/.claude/references/chiplet_server_cadence_inventory.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "https://github.com/The-OpenROAD-Project/asap7"
source_quality: local-primary
last_verified: 2026-07-09
flow_stages: [drc, lvs, pex, signoff]
topic_tags:
  - "pdk/asap7"
  - "area/physical-design"
  - "concept/drc"
  - "concept/lvs"
  - "concept/pex"
confidence: high
---

# ASAP7 Calibre Deck and Physical Verification Boundary

## Boundary Statement

The local ASAP7 package includes Calibre usage instructions and placeholder/reference directory structure. The public repository README and usage note state that real Calibre decks are not part of the GitHub repository and must be downloaded separately from the ASU ASAP page. Therefore, the Babel harness must not treat the checked `calibre` directory as proof that full DRC/LVS/xACT signoff is executable.

## Live Server Facts

| Item | Current fact |
|---|---|
| Calibre executable | Not established by the Cadence inventory; do not assume. |
| Pegasus executable | Not found in the recorded Cadence inventory. |
| Virtuoso/Spectre | Not found on PATH in the recorded inventory. |
| Calibre rule files | No checked `.rul` rule files were found in the live probe of the bundled `calibre` tree. |
| CDL | r28 CDL files exist and can serve as reference collateral if a qualified LVS flow is later enabled. |
| QRC | Cadence QRC through Innovus `extractRC` is the current harness extraction route. |

## Allowed Claims

The project may claim:

- physical implementation was attempted with Innovus using ASAP7 LEF/Lib/QRC inputs;
- Innovus route/design checks were run if logs prove it;
- GDS StreamOut was generated if stream logs and artifacts exist;
- extraction used the selected ASAP7 QRC tech file if the Innovus extraction log proves it;
- LVS or PEX readiness is partial when CDL/GDS/layermap collateral exists but real decks are absent.

The project must not claim:

- Calibre DRC/LVS/xACT signoff;
- production LVS clean;
- foundry deck equivalence;
- product-level PEX signoff;
- waiver-free manufacturability.

## Deck Qualification Checklist

Before enabling a future Calibre or Pegasus gate:

```text
[ ] Deck source and version recorded.
[ ] License and redistribution policy checked.
[ ] DRC, LVS, and PEX rule paths exist.
[ ] Tool executable and version probed.
[ ] Small known-good testcell run completed.
[ ] Layer map and device recognition checked.
[ ] Waiver policy documented.
[ ] Output parser integrated into harness gates.
```

## Harness Behavior

- Fail closed if a user requests `calibre-signoff` and decks are absent.
- Prefer explicit `UNAVAILABLE_DECK` or `TOOL_NOT_FOUND` markers over silent skip.
- If Innovus native checks are used, label them as Innovus checks, not Calibre signoff.
- Keep DRC/LVS/PEX evidence separate from timing and power evidence.

## Future Upgrade Path

A future signoff upgrade can add:

- ASU-provided Calibre decks in a site-controlled path;
- Calibre executable inventory;
- Pegasus/Quantus/Tempus availability if installed and validated;
- rule-deck checksum recording;
- regression designs for DRC/LVS/PEX smoke tests.

