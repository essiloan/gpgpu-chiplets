---
module: M05
type: FSM
status: complete
parent: chiplet_top
module_type: io
generated: 2026-07-07
---

# FSM — hipi_elec_phy_training_fsm (M05)

Source: arch_doc.md §3.4, GB/T 46280.5 (2.5D PHY).

## 状态列表

| 状态 | 描述 |
|------|------|
| SEND_PATTERN   | 通过 hipi_tx 发送已知 training pattern（PRBS / idle）|
| DESKEW         | 接收端 deskew per-lane |
| REPAIR         | lane reversal / repair（替换坏 lane）|
| LOOPBACK_SELF  | 内部 loopback self-test（M04 protocol loopback） |
| READY          | training 完成；可传 data flit |
| FAIL           | training 失败（不可恢复） |

## 转移表

| 当前 | 条件 | 目标 | 副作用 |
|------|------|------|--------|
| SEND_PATTERN | start_training=1 (boot_fsm S4) | SEND_PATTERN | tx_pattern=PRBS31 |
| SEND_PATTERN | pattern_sent_for_N_cycles | DESKEW | — |
| DESKEW | all_lanes_deskewed | REPAIR | — |
| DESKEW | deskew_timeout (1024 hipi_sb_clk) | FAIL | irq_link_fatal=1 |
| REPAIR | lanes_repaired OR no_bad_lanes | LOOPBACK_SELF | — |
| LOOPBACK_SELF | loopback_pass | READY | report LINK_STATE=READY |
| LOOPBACK_SELF | loopback_fail | FAIL | report LINK_STATE=ERROR |
| READY | link_loss OR retrain_req (CSR) | SEND_PATTERN | restart |
| FAIL | csr_reset_link | SEND_PATTERN | retry |

## Mermaid 状态图

```mermaid
stateDiagram-v2
    [*] --> SEND_PATTERN
    SEND_PATTERN --> DESKEW: pattern_sent
    DESKEW --> REPAIR: all_deskewed
    DESKEW --> FAIL: timeout
    REPAIR --> LOOPBACK_SELF: lanes_ok
    LOOPBACK_SELF --> READY: pass
    LOOPBACK_SELF --> FAIL: fail
    READY --> SEND_PATTERN: retrain_req
    FAIL --> SEND_PATTERN: csr_reset_link
```
