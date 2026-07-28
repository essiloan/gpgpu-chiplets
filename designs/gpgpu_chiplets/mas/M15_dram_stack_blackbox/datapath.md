---
title: "M15 dram_stack_blackbox — Datapath (model-only)"
module_id: M15
status: complete
model_only: true
revision: "mas-v3-g3-directed-fix-A-2026-07-12-mirror-2342"
---

# M15 dram_stack_blackbox — Datapath

## 1. Pipeline / latency (behavioral model)
- tRCD = 4 cycles, tRL = 4, tWL = 2, tRP = 4, tRFC = 32 (per dram_timing_refresh_ras_model.yaml).
- Write-completion latency: after WRITE absorbed → row commit (modeled) → ECC_CHECK → REFRESH_CHK → DURABLE → wr_rsp_valid. Total modeled wr_rsp latency ≈ tWL + 2 model cycles (clean path); +1 cycle on FAULT arc.

## 2. Critical path
- Behavioral model; no real critical path (not synthesized).

## 3. Queue/buffer
- Storage array (4 dies × 256 MiB × 8 = behavioral; `reg [7:0] mem [0:depth]` per die for sim).
- Write-completion pending table: up to 8 entries mirroring M14's 8 W-contexts.

## 4. CDC FIFO params: none (single clk_mem domain on digital side; TSV PHY interior is blackbox).

## 5. TSV bundle composition (mirror — 1228 in + 1114 out = 2342 total)
- from controller (1228 in): cmd16 + cmd_tag8 + addr48 + cmd_valid1 + wdata1024 + wmask128 + wvalid1 + rready1 + wr_rsp_ready1.
- to controller (1114 out): cmd_ready1 + wready1 + rdata1024 + rdata_tag8 + rvalid1 + rresp2 + rpoison1 + ecc_status16 + bist_repair_status8 + thermal40 + wr_rsp_valid1 + wr_rsp_tag8 + wr_rsp_code2 + wr_rsp_poison1.

## 6. Data/control/test
- Data: TSV bundle (2342-bit, separate unidirectional wdata+rdata + tagged write-completion; manifest: mas/interfaces/wide_tsv.yaml) ↔ storage model.
- Test: BISR runs against this model; NOT MBIST-target on logic die (model interior excluded from coverage).
