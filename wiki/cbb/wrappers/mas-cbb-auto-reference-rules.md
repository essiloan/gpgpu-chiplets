---
title: MAS CBB Auto Reference Rules
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/wrappers/mas-cbb-auto-reference-rules.md"
  - "local:designs/gpgpu_chiplets/cbb/manifest.json"
  - "local:.claude/scripts/cbb/render_cbb_collateral.py"
  - "local:wiki/cbb/governance/cbb-reuse-governance-and-selection-matrix.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "formal"
  - "cdc"
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/cbb"
  - "concept/mas"
confidence: high
name: mas-cbb-auto-reference-rules
version: 0.1.0
---

# MAS CBB Auto Reference Rules

## Purpose

This note defines how MAS should reference reusable CBBs so later RTL, CDC/RDC, assertion, and verification stages can consume the same local knowledge without reinterpreting free-form prose.

## Required MAS Shape

Every module using a known CBB should include:

```json
{
  "name": "u_cmd_fifo",
  "interface": "valid-ready command FIFO",
  "reuse": "sync-fifo",
  "cbb": {
    "module": "cbb_sync_fifo",
    "implementation": "designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv",
    "wiki": "wiki/cbb/fifo-buffer/sync-fifo.md",
    "assertions": "designs/gpgpu_chiplets/cbb/sva/gpgpu_chiplets_cbb_bind.sv",
    "cdc_class": "none",
    "parameters": {
      "Width": 128,
      "Depth": 4
    }
  }
}
```

The top-level `reuse` string is the canonical lookup key. The nested `cbb` object is optional in the current schema but required by this design rule for generated RTL and verification traceability.

## Lookup Priority

When fields disagree, consumers must use the following priority:

1. `designs/gpgpu_chiplets/cbb/manifest.json`
2. `wiki/cbb/**` contract note referenced by manifest
3. MAS module-local `cbb` override
4. free-form MAS interface text

MAS may narrow parameters, instance names, and clock/reset binding. MAS must not weaken the CBB behavioral contract.

## Generated Collateral

Run:

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/cbb/render_cbb_collateral.py --root . --design gpgpu_chiplets
```

Outputs:

| output | purpose |
|---|---|
| `designs/gpgpu_chiplets/cbb/generated/cbb_reuse_manifest.json` | MAS-to-CBB usage table and missing reuse names. |
| `designs/gpgpu_chiplets/formal/cbb_bind_auto.sv` | Verification/formal bind deck wrapper. |
| `designs/gpgpu_chiplets/cdc/cbb_cdc_waiver_auto.tcl` | Project CBB CDC/RDC waiver deck copy. |

## CDC Class Mapping

| reuse | cdc_class | rule |
|---|---|---|
| `2ff-sync` | `single-bit-or-gray-vector` | Legal for single-bit level or Gray pointer bits only. |
| `reset-synchronizer` | `reset-release` | Legal for async-assert sync-release reset only. |
| `pulse-toggle-synchronizer` | `event-toggle` | Requires bounded event rate. |
| `async-fifo-gray-pointer` | `async-fifo-gray-pointer` | Required for multi-bit ordered CDC traffic. |
| `sync-fifo`, `skid-buffer`, `stream-register-pipeline-cut` | `none` | Same-clock only. |
| `round-robin-arbiter`, `fixed-priority-arbiter` | `none` | Same-clock or combinational local arbitration only. |
| `credit-counter-outstanding-scoreboard` | `none` | Same-clock outstanding accounting. |

## Validation Rules

Before RTL handoff:

- every non-`none` `reuse` value in MAS must exist in `manifest.json`;
- every CBB with `cdc_class != none` must have clock/reset domains in MAS;
- every CBB instance that can stall data must include valid-ready stability assertions;
- every arbitration CBB must state fixed-priority or fairness assumptions;
- every generated wrapper using CBB collateral must include the CBB RTL file list or explicitly provide an equivalent implementation.

## GPGPU Chiplet Constraints

CBB auto-reference is allowed only for wrappers, adapters, top-level fabric glue, CSR/debug shell, reset/clock shell, security/DFx shell, and verification harnesses. It must not modify frozen GPGPU or DRAM VIP core internals.
