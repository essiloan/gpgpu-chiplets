---
title: ASAP7 PDK Positioning and Authority Boundary
type: design-note
status: reviewed
scope: Babel/cadence_harness ASAP7 no-tapeout physical flow
source_links:
  - "local:/home/s8/PDK/asap7/README.md"
  - "local:/home/s8/PDK/asap7/asap7_pdk_r1p7/docs/mej_paper_asap7.pdf"
  - "local:/home/s8/Babel/.claude/references/server_asap7_inventory.md"
  - "https://github.com/The-OpenROAD-Project/asap7"
  - "https://doi.org/10.1016/j.mejo.2016.04.006"
source_quality: mixed-primary
last_verified: 2026-07-09
flow_stages: [architecture, physical-design, signoff]
topic_tags: [pdk/asap7, area/physical-design, concept/design-authority, status/design-relevant]
confidence: high
---

# ASAP7 PDK Positioning and Authority Boundary

## Scope

This note defines how ASAP7 should be interpreted inside the `gpgpu_chiplets` Cadence harness. ASAP7 is the no-tapeout process target for synthesis, physical design, report generation, and relative PPA exploration. It is not a foundry production PDK and must not be used to claim manufacturability.

## Project Interpretation

The ASAP7 paper describes a 7 nm predictive FinFET PDK developed with Arm collaboration for academic use, based on plausible node assumptions but not tied to a specific foundry. The local ASAP7 repository README reports PDK version 1.7 and the 7.5-track standard-cell library version 28. For this project, those facts mean:

| Topic | Project rule |
|---|---|
| Process target | Use ASAP7 for consistent no-tapeout RTL-to-layout experimentation and report generation. |
| PPA meaning | Treat area/timing/power as relative evidence under a predictive technology model. |
| Manufacturing claim | Do not claim foundry signoff, mask readiness, silicon correlation, or production manufacturability. |
| Tool execution | Use live Chiplet_Server PDK files and Babel references as the executable source of truth. |
| Architecture impact | Physical feedback can guide wrapper, adapter, floorplan, clock/reset, and datapath staging choices; it must not rewrite the frozen GPGPU or DRAM core semantics. |

## Authority Order

1. `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` for architecture scope and banned features.
2. Live PDK inventory under `/home/s8/PDK/asap7` for asset availability.
3. `.claude/references/asap7_cadence_assets.md` and `.claude/references/asap7_cadence_corners.md` for harness defaults.
4. ASAP7 DRM for detailed layer and rule references.
5. Public ASAP7 repository and papers for version, scope, citation, and background.
6. Cadence product pages for product-role vocabulary only; local tool probes decide executable availability.

## Non-Drift Rules

- Keep this wiki focused on PDK binding and physical-flow implications.
- Do not use ASAP7 documentation to introduce UCIe, CXL, PCIe, coherent host memory, full IOMMU, or new compute chiplets.
- Do not change GPGPU/DRAM core parameters because an ASAP7 report is hard to close; document the failure and stage wrapper-level mitigations.
- Do not use OpenROAD platform settings as direct Cadence defaults without mapping LEF/Lib/QRC/corner names to the local server.

## Design Decisions Supported

ASAP7 evidence can support these project decisions:

- floorplan utilization and congestion thresholds for the wrapper and AXI fabric;
- standard-cell Vt mix policy for non-core wrapper logic;
- `CLK_SYS=500 MHz` closure risk classification;
- QRC and MMMC coverage language in signoff reports;
- GDS StreamOut and merge expectations;
- physical verification claim boundaries.

ASAP7 evidence cannot support these claims without additional proof:

- product-level timing closure on a real foundry process;
- production DRC/LVS/PEX signoff;
- package, TSV, HBM PHY, or HIPI PHY silicon signoff;
- silicon power, IR/EM, or thermal correlation;
- final pad-ring or IO-library readiness.

## Required Wording in Reports

Use this wording pattern for formal reports:

```text
This run used the Chiplet_Server ASAP7 predictive PDK binding at /home/s8/PDK/asap7
for no-tapeout physical exploration. PPA and signoff reports are local harness
evidence, not foundry manufacturing signoff.
```

