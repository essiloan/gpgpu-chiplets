---
title: "CBB Implementation Collateral Plan 2026-07-09"
type: design-note
status: reviewed
source_links:
  - "local:doc/cadence_harness/cbb-implementation-collateral-plan-2026-07-09.md"
  - "local:designs/gpgpu_chiplets/cbb/README.md"
  - "local:wiki/cbb/wrappers/mas-cbb-auto-reference-rules.md"
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/cbb, concept/agent-workflow]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# CBB Implementation Collateral Plan

## Objective

Close the first set of remaining CBB gaps after the enterprise wiki expansion:

- project-local RTL CBB starter package;
- bindable SVA and formal target matrix;
- CDC/RDC intent and project waiver templates;
- MAS-to-CBB automatic reference rules;
- deterministic render/validate scripts.

## Implemented Assets

| asset | location |
|---|---|
| CBB implementation README | `designs/gpgpu_chiplets/cbb/README.md` |
| CBB manifest | `designs/gpgpu_chiplets/cbb/manifest.json` |
| CBB RTL package | `designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv` |
| CBB RTL file list | `designs/gpgpu_chiplets/cbb/rtl/filelist.f` |
| CBB SVA library | `designs/gpgpu_chiplets/cbb/sva/gpgpu_chiplets_cbb_sva.sv` |
| CBB bind deck | `designs/gpgpu_chiplets/cbb/sva/gpgpu_chiplets_cbb_bind.sv` |
| CBB formal targets | `designs/gpgpu_chiplets/cbb/formal/cbb_formal_targets.yaml` |
| CDC/RDC intent | `designs/gpgpu_chiplets/cdc/cbb_cdc_rdc_intent.yaml` |
| Project CDC waiver deck | `designs/gpgpu_chiplets/cdc/cbb_project_waiver.tcl` |
| Collateral renderer | `.claude/scripts/cbb/render_cbb_collateral.py` |
| Collateral validator | `.claude/scripts/cbb/validate_cbb_collateral.py` |
| MAS CBB reference rules | `wiki/cbb/wrappers/mas-cbb-auto-reference-rules.md` |

## Non-Goals

- No modification to `designs/gpgpu_chiplets/rtl/gpgpu`.
- No modification to `designs/gpgpu_chiplets/rtl/dram`.
- No claim of final signoff; this is starter collateral that must pass lint/CDC/formal/synthesis when integrated.
- No full AXI/HIPI bridge RTL is generated here.

## Validation Command

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/cbb/validate_cbb_collateral.py --root . --design gpgpu_chiplets
$BB_CAD_PYTHON .claude/scripts/cbb/render_cbb_collateral.py --root . --design gpgpu_chiplets
```

## Remaining Work After This Plan

- Run Cadence/Jasper lint and CDC when an integrated top-level/file list exists.
- Add CBB-specific formal proofs beyond bindable safety assertions.
- Extend CBB package with SRAM/ECC and AXI-Lite decoupler RTL when those wrappers are concretely needed by MAS.
- Teach `bb-rtl-coder` to instantiate CBB modules automatically from `reuse` fields rather than only documenting the mapping.
