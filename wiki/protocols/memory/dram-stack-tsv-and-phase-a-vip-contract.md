---
title: DRAM Stack TSV and Phase A VIP Contract
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets memory subsystem
source_links:
  - "https://www.jedec.org/"
  - "https://www.businesswire.com/news/home/20250416843598/en/JEDEC-and-Industry-Leaders-Collaborate-to-Release-JESD270-4-HBM4-Standard-Advancing-Bandwidth-Efficiency-and-Capacity-for-AI-and-HPC"
  - "https://www.cadence.com/en_US/home/resources/datasheets/integrity-3d-ic-platform-ds.html"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/rtl/dram/DRAM_AXI_VIP.sv"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "mas"
  - "rtl"
  - "verification"
  - "physical-design"
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/memory"
  - "concept/hbm"
  - "status/design-relevant"
confidence: high
---

# DRAM Stack TSV and Phase A VIP Contract

## Decision

The product architecture shall describe a 3D stacked DRAM target behind a logic-die memory controller and TSV-native interface. The current `DRAM_AXI_VIP` is only a Phase A AXI functional model. It must not be renamed or treated as the final memory controller, HBM PHY, TSV PHY, refresh scheduler or product RAS implementation.

## Evidence

JEDEC public materials establish HBM as a standards family for high bandwidth stacked DRAM. Cadence 3D-IC material emphasizes that stacked-die systems need system-level planning across power, thermal, timing, inter-die physical verification and TSV/bump planning. Local RTL shows `DRAM_AXI_VIP` is a behavioral AXI memory model with 1024-bit data and fixed latency style behavior, suitable for early integration but not a physical memory subsystem.

## Two-Layer Contract

```text
dram_axi_vip_phase_a_model
  AXI4 slave
  DATA_WIDTH = 1024
  STRB_WIDTH = 128
  ID_WIDTH = 8
  default single-bank capacity = 256 MiB
  fixed latency/backpressure/error-injection model

dram_stack_tsv_product_contract
  controller behind AXI or internal memory command boundary
  TSV-native Wide-IO/HBM-like command/data interface
  capacity target about 512 MiB
  banking/interleave/refresh/ECC/scrub/thermal/RAS policy
```

## Phase A Wrapper Rule

If 512 MiB capacity is required during Phase A, instantiate two unmodified 256 MiB `DRAM_AXI_VIP` banks behind a top-level wrapper. Do not modify the single-bank VIP core parameters.

```text
dram_phase_a_wrapper
  addr[28] = 0 -> DRAM_AXI_VIP bank0
  addr[28] = 1 -> DRAM_AXI_VIP bank1
  merge read/write responses
  expose bank counters and decode_error
```

If two banks are too costly for the current regression, keep one bank and document the 256 MiB limitation in test reports.

## Product Contract Fields

```yaml
dram_stack_tsv_product_contract:
  capacity_target_mib: 512
  stack_count: 1
  interface_style: "Wide-IO/HBM-like TSV-native behind controller"
  min_transaction_bytes: 128
  interleave_granularity_bytes: "TBD by performance model"
  ecc_policy: "architected, implementation deferred"
  scrub_policy: "architected, implementation deferred"
  poison_policy: "required visible fault propagation"
  thermal_throttle_policy: "required status and throttle hook"
  counters:
    - read_beats
    - write_beats
    - bank_conflict_or_bank_select
    - poison_generated
    - init_fail
```

## Verification

Minimum Phase A tests:

1. AXI single-beat and burst read/write.
2. Byte mask correctness with 128-byte strobes.
3. Bank select for both banks when enabled.
4. Backpressure and fixed-latency behavior.
5. Error injection to poison/fault path.
6. Capacity boundary check at top of valid region and reserved hole.

## Banned Interpretations

- Do not treat VIP backdoor tasks as host ABI.
- Do not alter VIP data width, ID width, latency or capacity parameters to match wishful architecture.
- Do not claim HBM/JEDEC compliance without a controller/PHY and standard clause review.
- Do not merge HIPI D2D protocol details into the memory TSV contract.

