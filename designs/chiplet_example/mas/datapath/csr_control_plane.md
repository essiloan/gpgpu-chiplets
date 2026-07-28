---
module: M01 (CSR fabric)
type: datapath
status: complete
parent: M01
module_type: control
generated: 2026-07-07
---

# Datapath — CSR / Control Plane Fabric (M01b csr_decoder_router)

Source: arch_doc.md §3.6, §4.2, mas.md §2.8, §7.3.

## 拓扑

```mermaid
graph TB
    Host["host_csr_* (AXI4-Lite)<br/>32b addr, 32b data<br/>csr_clk"]
    M01b["M01b csr_decoder_router<br/>top 8b addr decode"]
    BR_csr["M03h bridge_csr_block<br/>0xFF00_0000_8000..BFFF"]
    HIP_csr["M04d hipi_csr<br/>0xFF00_0000_4000..7FFF"]
    CPM_csr["M01 internal CSR<br/>0xFF00_0000_0000..3FFF"]
    PRX_csr["M12e proxy_csr_block<br/>0xFF00_0000_C000..FFFF"]
    DBG_csr["M06 debug_dfx CSR<br/>0xFD00_0000_0000..FFFF"]

    Host --> M01b
    M01b -->|core_clk sync-fifo| BR_csr
    M01b -->|hipi_sb_clk sync-fifo| HIP_csr
    M01b -->|csr_clk local| CPM_csr
    M01b -->|mem_clk sync-fifo| PRX_csr
    M01b -->|hipi_sb_clk sync-fifo| DBG_csr
```

## CSR map（per arch_doc §5）

| Range | Target | Clock | Notes |
|-------|--------|-------|-------|
| `0xFF00_0000_0000..3FFF` | M01 control_plane_master internal CSR | csr_clk | boot_fsm_state, reset/clock gating, irq_aggregator status |
| `0xFF00_0000_4000..7FFF` | M04d hipi_csr | hipi_sb_clk | LINK_STATE, training ctrl, loopback |
| `0xFF00_0000_8000..BFFF` | M03h bridge_csr | core_clk | window_base/limit, table depth, timeout threshold, error status |
| `0xFF00_0000_C000..FFFF` | M12e proxy_csr | mem_clk | cfg_read_latency, cfg_ecc, error counter |
| `0xFD00_0000_0000..FFFF` | M06 debug_dfx CSR | hipi_sb_clk | **owner: debug_dfx_plane (Fix 5a, CON-05 CLOSED)**; debug_lock, trace_trigger, err_inject_mux, backed by 4 KB trace FIFO |

## 关键 CSR 寄存器（仅列最重要）

> **Iter3 Fix 2**：本节为人类可读镜像；machine-readable 权威视图见 `mas.json register_blocks[]`。
> 冲突以 mas.json 为准。所有 CSR 已在 mas.json `register_blocks[]` 中按 block 全量列出；每个
> register 含 offset/name/width/access/reset/clock/side_effects/description 9 字段；block、
> owner_module、base 在 block 层级，所有 register 通过 parent 继承。

### hipi_csr
| 偏移 | 名称 | 位宽 | 默认 | 说明 |
|------|------|------|------|------|
| 0x00 | LINK_STATE | 3  | 0 (DOWN) | RO |
| 0x04 | LINK_CTRL  | 4  | 0 | bit0: train_req; bit1: link_reset; bit2: fallback_enable (R-06) |
| 0x08 | TRAINING_STATUS | 16 | 0 | per-lane pass/fail bitmap |
| 0x0C | LINK_ERROR_COUNTER | 16 | 0 | RC, saturating CRC-9 failure counter; write-any-to-clear |

### bridge_csr
| 偏移 | 名称 | 位宽 | 默认 | 说明 |
|------|------|------|------|------|
| 0x00 | WIN_BASE | 48 | 0xFD00_0000_0000 | local window base |
| 0x08 | WIN_LIMIT | 32 | 0x0001_0000 | window size in bytes |
| 0x10 | SRC_ID_TABLE_DEPTH | 8 | 32 | RO, must == parameter SRC_ID_TABLE_DEPTH |
| 0x14 | TIMEOUT_CYCLES | 32 | 4096 | per-outstanding-entry timeout; formula in mas.md §5.8 |
| 0x18 | BRIDGE_ERROR_STATUS | 5 | 0 | **sticky, W1C**; bit values: 0=BRIDGE_DECODE, 1=BRIDGE_TIMEOUT, 2=HIPI_LINK_ERROR, 3=MEM_ECC_FATAL, 4=SECURITY_FAULT (Fix 5b, §5.7) |
| 0x1C | IRQ_BRIDGE_ERROR | 1 | 0 | RO, aggregated irq_bridge_error mirror |

### proxy_csr
| 偏移 | 名称 | 位宽 | 默认 | Side Effects |
|------|------|------|------|--------------|
| 0x00 | CFG_READ_LATENCY | 16 | 50 | none |
| 0x04 | CFG_WRITE_LATENCY | 16 | 20 | none |
| 0x08 | CFG_ECC_ENABLE | 1 | 1 | toggles single-bit correction; double-bit raises irq_mem_ecc_fatal |
| 0x0C | CFG_THERMAL_THROTTLE_PCT | 7 | 0 | **AMB-03 fix (Iter3 confirmed)**: every 100-cycle window, gate `s_axi_r_ready` and `s_axi_aw_ready` for N cycles where N=cfg_thermal_throttle_pct |
| 0x10 | MEM_ECC_ERROR_COUNTER | 16 | 0 | RC, saturating single+double ECC events; write-any-to-clear |

### debug_dfx（Iter3 Fix 5a，新增完整块）
| 偏移 | 名称 | 位宽 | 默认 | 说明 |
|------|------|------|------|------|
| 0x00 | DEBUG_LOCK | 32 | 0 | write 0xDEADBEEF to unlock; any other value blocks ERR_INJECT_* and TRACE_* writes |
| 0x04 | TRACE_CTRL | 4 | 0 | bit0=trace_enable, bit1=trigger_on_irq, bit2=trigger_on_link_error, bit3=circular_mode |
| 0x08 | TRACE_STATUS | 16 | 0 | RO; bits[15:0]=entries_written in 4 KB trace FIFO |
| 0x0C | ERR_INJECT_CTRL | 8 | 0 | bit0=err_inj_crc, bit1=err_inj_ecc_single, bit2=err_inj_ecc_double, bit3=err_inj_arq_drop, bit4=err_inj_mem_ecc; write bit triggers one event |

> `CFG_AXSIZE_FIXUP_EN` 已删除（FEAS-01 fix）；本表不再列出。

## 关键架构断言

- `assert_csr_access_no_data_plane_interference`: CSR 访问不影响 outstanding_tracker

## CDC 处理

- host → bridge CSR：`sync-fifo` (async, 32b addr+32b data+2b resp)
- host → hipi CSR：`sync-fifo` (同上)
- host → proxy CSR：`sync-fifo` (同上)
- 所有 CSR 写返回的 b_resp 路径同样经 `sync-fifo` 反向
