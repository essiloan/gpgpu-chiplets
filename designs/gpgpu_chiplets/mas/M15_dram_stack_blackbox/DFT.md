---
title: "M15 dram_stack_blackbox — DFT"
module_id: M15
status: complete
model_only: true
revision: "mas-v3-g3-directed-fix-A-2026-07-12-mirror-2342"
---

# M15 dram_stack_blackbox — DFT

## 1. Controllability / observability: bist_status_o (8b) + thermal_o (40b) observable via M14/M05. BIST fail_code observable via bist_repair_status field.
## 2. Scan: NOT scanned (model-only; `ifndef SYNTHESIS).
## 3. MBIST: BISR March-C runs against the model on mem_init; NOT logic-die MBIST target. Explicit FAIL path latches fail_code for M14/M05 observability.
## 4. JTAG: indirect.
## 5. Blackbox-boundary: M15 IS the blackbox; storage array + TSV PHY interior EXCLUDED from coverage denominator per SYS-058.
## 6. Denominator rule: M15 interior (storage + TSV PHY + write_completion_model + storage_model FSMs) EXCLUDED; M14 controller counted.
