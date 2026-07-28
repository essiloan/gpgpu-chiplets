---
title: Multi-Die DFT and IEEE 1838 Test Access Checklist
type: pd-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets DFT
source_links:
  - "https://standards.ieee.org/ieee/1838/5073/"
  - "https://ieeexplore.ieee.org/document/9036129"
  - "https://community.cadence.com/cadence_blogs_8/b/breakfast-bytes/posts/ieee-1838-taking-test-into-the-third-dimension"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "verification"
  - "physical-design"
  - "signoff"
topic_tags:
  - "area/chiplet"
  - "area/physical-design"
  - "concept/dft"
  - "concept/signoff"
  - "status/design-relevant"
confidence: high
---

# Multi-Die DFT and IEEE 1838 Test Access Checklist

## Scope

This project is no-tapeout and does not claim IEEE 1838 compliance. It should still adopt IEEE 1838-like architecture concepts because the target includes a logic die plus 3D stacked DRAM boundary and D2D/HIPI access.

## Evidence

IEEE Std 1838 is a die-centric test access architecture for dies intended to be part of a multi-die stack. Public summaries identify key concepts such as die wrapper register, serial control mechanism and optional flexible parallel port. Cadence commentary is useful secondary context for practical 3D DFT planning, but the IEEE standard remains the primary reference.

## Phase A Architecture Checklist

| Item | Required Phase A representation |
|---|---|
| Die wrapper concept | Top-level ports or wrappers clearly separate logic die external boundary, HIPI boundary and TSV DRAM boundary. |
| Serial control / test access | JTAG/IJTAG-like behavioral access path for status, loopback, reset and error injection. |
| Inter-die test | HIPI loopback/PRBS/error counter model; TSV DRAM boundary test hooks or wrapper status. |
| Pre/post-stacking assumption | Document what is tested before GPGPU release and after DRAM/HIPI init. |
| Bypass/isolation | Ability to hold GPGPU reset while testing controller/HIPI/DRAM wrapper. |
| Lifecycle gating | DFT/debug modes controlled by lifecycle/debug policy. |

## Required Registers or Signals

```yaml
dft_debug:
  test_mode_en:
  lifecycle_allows_test:
  hipi_loopback_en:
  hipi_prbs_en:
  hipi_lane_error_inject:
  dram_bist_or_quick_check_start:
  dram_bist_or_quick_check_status:
  wrapper_bypass_en:
  scan_or_jtag_status:
```

## Verification

Minimum tests:

1. Boot status can be read while GPGPU is held in reset.
2. HIPI loopback status works without DRAM traffic.
3. DRAM quick check can run before GPGPU release.
4. Locked lifecycle blocks destructive test controls.
5. Fatal DFT/test mode misuse raises alert or access fault.

## Physical Design Notes

- Keep test/debug pins and lifecycle signals stable in top-level naming.
- Plan where TSV/memory boundary ports sit in floorplan documentation, even if modeled.
- Do not let scan/DFT assumptions become hidden RTL side effects.
- Record which items are behavioral only, structural RTL, or expected signoff collateral.

## Non-Goals

No ATPG insertion, product scan chain synthesis, full MBIST, real FPP, production test pattern generation or foundry signoff is required at this stage. These must remain explicit future work, not implied completed features.

