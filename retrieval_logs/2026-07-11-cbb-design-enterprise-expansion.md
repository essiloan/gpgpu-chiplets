---
title: "Retrieval Log: GPGPU Chiplets CBB Design Enterprise Expansion"
type: retrieval-log
status: reviewed
date: 2026-07-11
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/cbb, concept/provenance]
---

# Retrieval Objective

Identify authoritative behavior, architecture, implementation and verification
evidence needed to expand `designs/gpgpu_chiplets/cbb` without drifting from
`wiki/cbb` contracts or `gpgpu_chiplets` frozen architecture.

# Local Queries and Audits

```text
find designs/gpgpu_chiplets/cbb -maxdepth 3 -type f
find wiki/cbb -maxdepth 3 -type f
rg -n -i "cbb|fifo|arbiter|skid|register slice|cdc|ecc|sram wrapper" designs/gpgpu_chiplets/idea .claude doc/cadence_harness
rg -n "^(module|endmodule)|assert property|assume property|cover property" designs/gpgpu_chiplets/cbb
verilator --lint-only --Wall -f designs/gpgpu_chiplets/cbb/rtl/filelist.f
.claude/scripts/cbb/validate_cbb_collateral.py --root . --design gpgpu_chiplets
```

Local sources used:

- `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` and domain child documents;
- all organized `wiki/cbb/**` contracts and source map;
- `wiki/codingstyle/**` SystemVerilog style contracts;
- `wiki/verification/**` Verilator, coverage, CDC/RDC and cocotb-retirement policy;
- existing CBB manifest, RTL, SVA, renderer and validator.

# Web Queries

```text
site:opentitan.org/book hardware primitives prim_fifo_sync prim_fifo_async prim_ram_1p prim_secded official documentation
site:github.com/pulp-platform/common_cells SystemVerilog common_cells stream fifo arbiter CDC official repository
site:developer.arm.com/documentation/ihi0022/latest AMBA AXI AXI4-Lite specification official
site:verilator.org/guide/latest C++ simulation example official guide
PULP Platform common_cells documentation stream_register fifo_v3 rr_arb_tree GitHub
OpenTitan prim_fifo_async prim_ram_1p prim_secded documentation source official GitHub
Sunburst Design asynchronous FIFO Cummings SNUG 2002 official PDF
AMD ASYNC_REG Vivado official documentation Intel metastability synchronization official documentation
site:intel.com/content/www/us/en/docs/programmable Quartus Prime Pro metastability analysis synchronizer chain user guide 2025
site:opentitan.org/book/hw/ip/rstmgr reset manager reset sequencing official
```

# Sources Checked

| source | type | status | use/reason |
|---|---|---|---|
| Arm AMBA AXI and ACE Protocol Specification, IHI 0022H | official standard | used | A3 handshake/channel dependency and B1 AXI4-Lite requirements |
| OpenTitan lowRISC Hardware Primitives | official maintained project docs | used | fixed primitive interfaces and technology-independent/dependent separation |
| OpenTitan Reset Manager specification/theory | official maintained project docs | used | reset cause, tree and synchronized-output design review |
| OpenTitan SRAM controller theory | official maintained project docs | used | SRAM wrapper/integrity boundary review |
| PULP `common_cells` official repository | maintained open hardware | used | family coverage and reusable RTL/DV architecture cross-check |
| PULP `axi` official repository | maintained open hardware | background | AXI component taxonomy; Arm remained normative |
| lowRISC style guide | maintained open hardware | used | naming, procedural blocks, file/module organization |
| Verilator 5.050 official guide | official tool docs | used | C++ model, coverage artifacts and analyzer workflow |
| AMD UG912 2026.1 `ASYNC_REG` | vendor primary | background | synchronizer recognition/placement intent only |
| Altera Quartus Prime 25.1 metastability docs | vendor primary | background | synchronizer chain/MTBF methodology cross-check only |
| Cummings SNUG 2002 async FIFO paper | industrial methodology | background | Gray FIFO derivation/hazard review; not copied or treated as current tool authority |
| DeepWiki/community summaries | secondary/community | rejected for claims | useful only as search leads; primary repositories/docs were consulted instead |
| Reddit/forum posts | contextual | rejected | not used for design-critical claims |

# Evidence Extracted

- Arm IHI 0022H A3.2.1: all five AXI channels use VALID/READY; information is
  stable until handshake; source VALID does not wait for READY; no
  combinational path is allowed between interface inputs and outputs.
- Arm IHI 0022H A3.3: AXI4 write response depends on accepted AW and W.
- Arm IHI 0022H B1.1: AXI4-Lite is single-beat, 32/64-bit, in-order and has no AXI IDs.
- OpenTitan primitives distinguish technology-independent and technology-dependent implementations behind fixed ports.
- PULP `common_cells` maintains explicit CDC, reset, stream, arbiter, counter, ECC and routing families.
- Current vendor CDC documentation ties chain recognition and timing constraints to meaningful MTBF/placement treatment.
- Verilator produces C++ models and real coverage artifacts; the official coverage analyzer merges and reports line/branch/toggle categories.

# Implementation Findings

- Initial remote CBB validation failed because the manifest-referenced CDC intent file was missing.
- Baseline RTL lint passed with only library-shape warnings.
- Coverage-enabled bound SVA generation on Verilator 5.050 produced an internal `V3Localize` error; bind-deck lint remained successful.
- The first C++ reset-controller test exposed `StateDrain` asserting reset prematurely; RTL and SVA were corrected.
- Final staged unit regression passed all ten targets and all 59 functional points.

# Gaps and Caveats

- External GitHub default branches are moving; no commit hash was claimed because a reliable hash retrieval was not completed.
- No complete local copy of the Arm PDF or vendor manuals was imported; URLs, document IDs, sections and access date are recorded.
- No formal engine proof, Cadence synthesis run, structural CDC/RDC report, AXI/HIPI compliance run or physical signoff was performed in the staged phase.
- Code coverage remains below project synthesis-readiness thresholds and must stay visible.
- No upstream RTL was copied; local implementations are adaptations guided by contracts and source evidence.
