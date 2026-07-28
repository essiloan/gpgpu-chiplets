---
title: "GPGPU Chiplets MAS Architecture Flowcharts"
type: microarchitecture-diagram-index
status: generated-reviewed
created: 2026-07-13
updated: 2026-07-13
source_of_truth: "../mas.json and M01-M18 module-local MAS/datapath/FSM"
---

# GPGPU Chiplets MAS Architecture Flowcharts

本目录包含一张全系统架构流程图和 M01-M18 全部 canonical module 的模块级流程图。SVG 用于 Markdown/Obsidian 内嵌阅读，DOT 是可维护的流程图源文件。图不会替代 MAS、datapath、FSM、接口 YAML 或 `mas.json`；出现差异时，以这些规格文件为准并重新生成图。

## Visual semantics

| 语义 | 颜色/线型 | 范围 |
| --- | --- | --- |
| Data | 蓝色实线 | AXI4、HIPI bulk、TSV payload |
| Control | 绿色实线 | AXI-Lite、FSM control、authorization |
| CDC | 紫色虚线 | 异步 FIFO、req/ack mailbox、epoch crossing |
| Clock/reset | 灰色点线 | root clock、reset、alive、epoch distribution |
| Test | 橙色实线 | JTAG、scan、MBIST、DWR/SCM/FPP |
| Fault/terminal | 红色虚线 | SLVERR/DECERR、timeout、FATAL、first-fault |
| Return/status | 青色/灰色 | B/R response、completion、telemetry |

## Diagram inventory

| ID | Scope | SVG | DOT source |
| --- | --- | --- | --- |
| SYS | [GPGPU Chiplets Full-System Architecture Flow](00_full_system_architecture_flow.md) | [00_full_system_architecture_flow.svg](svg/00_full_system_architecture_flow.svg) | [00_full_system_architecture_flow.dot](src/00_full_system_architecture_flow.dot) |
| M01 | [M01 gpgpu_chiplet_top Integration Flow](M01_gpgpu_chiplet_top_flow.md) | [M01_gpgpu_chiplet_top_flow.svg](svg/M01_gpgpu_chiplet_top_flow.svg) | [M01_gpgpu_chiplet_top_flow.dot](src/M01_gpgpu_chiplet_top_flow.dot) |
| M02 | [M02 Clock and Reset Management Flow](M02_clock_reset_manager_flow.md) | [M02_clock_reset_manager_flow.svg](svg/M02_clock_reset_manager_flow.svg) | [M02_clock_reset_manager_flow.dot](src/M02_clock_reset_manager_flow.dot) |
| M03 | [M03 Local System Controller Flow](M03_local_system_controller_flow.md) | [M03_local_system_controller_flow.svg](svg/M03_local_system_controller_flow.svg) | [M03_local_system_controller_flow.dot](src/M03_local_system_controller_flow.dot) |
| M04 | [M04 Security Policy Agent Flow](M04_security_policy_agent_flow.md) | [M04_security_policy_agent_flow.svg](svg/M04_security_policy_agent_flow.svg) | [M04_security_policy_agent_flow.dot](src/M04_security_policy_agent_flow.dot) |
| M05 | [M05 System CSR and Ownership Flow](M05_system_csr_flow.md) | [M05_system_csr_flow.svg](svg/M05_system_csr_flow.svg) | [M05_system_csr_flow.dot](src/M05_system_csr_flow.dot) |
| M06 | [M06 Control Ingress Ownership Flow](M06_ctrl_ingress_mux_flow.md) | [M06_ctrl_ingress_mux_flow.svg](svg/M06_ctrl_ingress_mux_flow.svg) | [M06_ctrl_ingress_mux_flow.dot](src/M06_ctrl_ingress_mux_flow.dot) |
| M07 | [M07 AXI-Lite Control Fabric Flow](M07_axil_ctrl_fabric_1m2s_flow.md) | [M07_axil_ctrl_fabric_1m2s_flow.svg](svg/M07_axil_ctrl_fabric_1m2s_flow.svg) | [M07_axil_ctrl_fabric_1m2s_flow.dot](src/M07_axil_ctrl_fabric_1m2s_flow.dot) |
| M08 | [M08 GPGPU Subsystem Wrapper Flow](M08_gpgpu_subsystem_wrapper_flow.md) | [M08_gpgpu_subsystem_wrapper_flow.svg](svg/M08_gpgpu_subsystem_wrapper_flow.svg) | [M08_gpgpu_subsystem_wrapper_flow.dot](src/M08_gpgpu_subsystem_wrapper_flow.dot) |
| M09 | [M09 GPGPU-to-Memory CDC Flow](M09_gpgpu_mem_cdc_bridge_flow.md) | [M09_gpgpu_mem_cdc_bridge_flow.svg](svg/M09_gpgpu_mem_cdc_bridge_flow.svg) | [M09_gpgpu_mem_cdc_bridge_flow.dot](src/M09_gpgpu_mem_cdc_bridge_flow.dot) |
| M10 | [M10 AXI Memory Fabric Flow](M10_axi_mem_fabric_2m1s_flow.md) | [M10_axi_mem_fabric_2m1s_flow.svg](svg/M10_axi_mem_fabric_2m1s_flow.svg) | [M10_axi_mem_fabric_2m1s_flow.dot](src/M10_axi_mem_fabric_2m1s_flow.dot) |
| M11 | [M11 HIPI Endpoint Flow](M11_hipi_endpoint_flow.md) | [M11_hipi_endpoint_flow.svg](svg/M11_hipi_endpoint_flow.svg) | [M11_hipi_endpoint_flow.dot](src/M11_hipi_endpoint_flow.dot) |
| M12 | [M12 HIPI-to-Memory CDC Flow](M12_hipi_mem_cdc_bridge_flow.md) | [M12_hipi_mem_cdc_bridge_flow.svg](svg/M12_hipi_mem_cdc_bridge_flow.svg) | [M12_hipi_mem_cdc_bridge_flow.dot](src/M12_hipi_mem_cdc_bridge_flow.dot) |
| M13 | [M13 HIPI Control CDC Flow](M13_hipi_ctrl_cdc_bridge_flow.md) | [M13_hipi_ctrl_cdc_bridge_flow.svg](svg/M13_hipi_ctrl_cdc_bridge_flow.svg) | [M13_hipi_ctrl_cdc_bridge_flow.dot](src/M13_hipi_ctrl_cdc_bridge_flow.dot) |
| M14 | [M14 DRAM Stack Controller Flow](M14_dram_stack_controller_flow.md) | [M14_dram_stack_controller_flow.svg](svg/M14_dram_stack_controller_flow.svg) | [M14_dram_stack_controller_flow.dot](src/M14_dram_stack_controller_flow.dot) |
| M15 | [M15 MEM1G_4H DRAM Blackbox Flow](M15_dram_stack_blackbox_flow.md) | [M15_dram_stack_blackbox_flow.svg](svg/M15_dram_stack_blackbox_flow.svg) | [M15_dram_stack_blackbox_flow.dot](src/M15_dram_stack_blackbox_flow.dot) |
| M16 | [M16 JTAG TAP and Debug Gateway Flow](M16_jtag_tap_debug_gateway_flow.md) | [M16_jtag_tap_debug_gateway_flow.svg](svg/M16_jtag_tap_debug_gateway_flow.svg) | [M16_jtag_tap_debug_gateway_flow.dot](src/M16_jtag_tap_debug_gateway_flow.dot) |
| M17 | [M17 Scan, OCC and MBIST Controller Flow](M17_dft_scan_mbist_controller_flow.md) | [M17_dft_scan_mbist_controller_flow.svg](svg/M17_dft_scan_mbist_controller_flow.svg) | [M17_dft_scan_mbist_controller_flow.dot](src/M17_dft_scan_mbist_controller_flow.dot) |
| M18 | [M18 Multidie Stack Test Wrapper Flow](M18_multidie_stack_test_wrapper_flow.md) | [M18_multidie_stack_test_wrapper_flow.svg](svg/M18_multidie_stack_test_wrapper_flow.svg) | [M18_multidie_stack_test_wrapper_flow.dot](src/M18_multidie_stack_test_wrapper_flow.dot) |

## Regeneration

在 Babel 根目录执行：

```bash
designs/gpgpu_chiplets/mas/flowcharts/render.sh
```

`render.sh` 只把 `src/*.dot` 确定性渲染为 `svg/*.svg`；它不会修改 MAS 规格。

## SYS. GPGPU Chiplets Full-System Architecture Flow

呈现 Host/HIPI、控制面、冻结 GPGPU、双主存储 fabric、1 GiB 3D DRAM、JTAG/DFT 及四异步功能时钟域之间的完整数据与控制关系。

**规格来源**：`../mas.md`, `../module_tree.md`, `../datapath/top_level_datapath.md`, `../fsm/top_level_coordination_fsm.md`

![GPGPU Chiplets Full-System Architecture Flow](svg/00_full_system_architecture_flow.svg)

[打开独立 Markdown](00_full_system_architecture_flow.md) | [打开 SVG](svg/00_full_system_architecture_flow.svg) | [查看 DOT 源文件](src/00_full_system_architecture_flow.dot) | [只读规格来源](../mas.md)

## M01. M01 gpgpu_chiplet_top Integration Flow

区分顶层数据、控制、测试、时钟复位与 IRQ 汇聚路径；M01 只做结构连接和组合使能，不拥有内部流水状态。

**规格来源**：`../M01_gpgpu_chiplet_top/MAS.md`, `../M01_gpgpu_chiplet_top/datapath.md`, `../M01_gpgpu_chiplet_top/FSM.md`

![M01 gpgpu_chiplet_top Integration Flow](svg/M01_gpgpu_chiplet_top_flow.svg)

[打开独立 Markdown](M01_gpgpu_chiplet_top_flow.md) | [打开 SVG](svg/M01_gpgpu_chiplet_top_flow.svg) | [查看 DOT 源文件](src/M01_gpgpu_chiplet_top_flow.dot) | [只读规格来源](../M01_gpgpu_chiplet_top/MAS.md)

## M02. M02 Clock and Reset Management Flow

呈现 PLL lock deadline、四域固定释放顺序、reset drain、epoch 一次递增与独立 ref-domain clock-loss 故障出口。

**规格来源**：`../M02_clock_reset_manager/MAS.md`, `../M02_clock_reset_manager/datapath.md`, `../M02_clock_reset_manager/FSM.md`

![M02 Clock and Reset Management Flow](svg/M02_clock_reset_manager_flow.svg)

[打开独立 Markdown](M02_clock_reset_manager_flow.md) | [打开 SVG](svg/M02_clock_reset_manager_flow.svg) | [查看 DOT 源文件](src/M02_clock_reset_manager_flow.dot) | [只读规格来源](../M02_clock_reset_manager/MAS.md)

## M03. M03 Local System Controller Flow

以 system_activity 七态模型呈现启动、降级、恢复 drain watchdog 和安全违规直达 LOCKED_FAIL_STOP 的控制闭环。

**规格来源**：`../M03_local_system_controller/MAS.md`, `../M03_local_system_controller/datapath.md`, `../M03_local_system_controller/FSM.md`

![M03 Local System Controller Flow](svg/M03_local_system_controller_flow.svg)

[打开独立 Markdown](M03_local_system_controller_flow.md) | [打开 SVG](svg/M03_local_system_controller_flow.svg) | [查看 DOT 源文件](src/M03_local_system_controller_flow.dot) | [只读规格来源](../M03_local_system_controller/MAS.md)

## M04. M04 Security Policy Agent Flow

呈现 strap/fuse 采样、非法 2'b11 强制映射 LOCKED、单向生命周期、firewall decision 与 first-fault clear 授权。

**规格来源**：`../M04_security_policy_agent/MAS.md`, `../M04_security_policy_agent/datapath.md`, `../M04_security_policy_agent/FSM.md`

![M04 Security Policy Agent Flow](svg/M04_security_policy_agent_flow.svg)

[打开独立 Markdown](M04_security_policy_agent_flow.md) | [打开 SVG](svg/M04_security_policy_agent_flow.svg) | [查看 DOT 源文件](src/M04_security_policy_agent_flow.dot) | [只读规格来源](../M04_security_policy_agent/MAS.md)

## M05. M05 System CSR and Ownership Flow

同时呈现 AXI-Lite read/write/SLVERR/DECERR、M04 授权清除、M08 launch/completion mailbox 与 HOST/DEVICE/RESULT ownership FSM。

**规格来源**：`../M05_system_csr/MAS.md`, `../M05_system_csr/datapath.md`, `../M05_system_csr/FSM.md`

![M05 System CSR and Ownership Flow](svg/M05_system_csr_flow.svg)

[打开独立 Markdown](M05_system_csr_flow.md) | [打开 SVG](svg/M05_system_csr_flow.svg) | [查看 DOT 源文件](src/M05_system_csr_flow.dot) | [只读规格来源](../M05_system_csr/MAS.md)

## M06. M06 Control Ingress Ownership Flow

呈现 HIPI/JTAG 双入口、64→32 唯一窄化边界、单 owner FSM、quiescent switch 和 drain timeout 的硬故障出口。

**规格来源**：`../M06_ctrl_ingress_mux/MAS.md`, `../M06_ctrl_ingress_mux/datapath.md`, `../M06_ctrl_ingress_mux/FSM.md`

![M06 Control Ingress Ownership Flow](svg/M06_ctrl_ingress_mux_flow.svg)

[打开独立 Markdown](M06_ctrl_ingress_mux_flow.md) | [打开 SVG](svg/M06_ctrl_ingress_mux_flow.svg) | [查看 DOT 源文件](src/M06_ctrl_ingress_mux_flow.dot) | [只读规格来源](../M06_ctrl_ingress_mux/MAS.md)

## M07. M07 AXI-Lite Control Fabric Flow

呈现 AW/W 关联、完整 prefix+window 解码、M08/M05 双从设备 register slice、256-cycle watchdog 与本地 DECERR。

**规格来源**：`../M07_axil_ctrl_fabric_1m2s/MAS.md`, `../M07_axil_ctrl_fabric_1m2s/datapath.md`, `../M07_axil_ctrl_fabric_1m2s/FSM.md`

![M07 AXI-Lite Control Fabric Flow](svg/M07_axil_ctrl_fabric_1m2s_flow.svg)

[打开独立 Markdown](M07_axil_ctrl_fabric_1m2s_flow.md) | [打开 SVG](svg/M07_axil_ctrl_fabric_1m2s_flow.svg) | [查看 DOT 源文件](src/M07_axil_ctrl_fabric_1m2s_flow.dot) | [只读规格来源](../M07_axil_ctrl_fabric_1m2s/MAS.md)

## M08. M08 GPGPU Subsystem Wrapper Flow

呈现 19-field atomic snapshot、duplicate-doorbell exactly-once FSM、冻结 GPU、16-entry source scoreboard、memory adapter 与 completion CDC。

**规格来源**：`../M08_gpgpu_subsystem_wrapper/MAS.md`, `../M08_gpgpu_subsystem_wrapper/datapath.md`, `../M08_gpgpu_subsystem_wrapper/FSM.md`

![M08 GPGPU Subsystem Wrapper Flow](svg/M08_gpgpu_subsystem_wrapper_flow.svg)

[打开独立 Markdown](M08_gpgpu_subsystem_wrapper_flow.md) | [打开 SVG](svg/M08_gpgpu_subsystem_wrapper_flow.svg) | [查看 DOT 源文件](src/M08_gpgpu_subsystem_wrapper_flow.dot) | [只读规格来源](../M08_gpgpu_subsystem_wrapper/MAS.md)

## M09. M09 GPGPU-to-Memory CDC Flow

呈现 AW/W/AR 正向与 B/R 反向五通道 CDC、25-bit sideband/epoch 检查、1088-cycle drain 和 EPOCH_FATAL。

**规格来源**：`../M09_gpgpu_mem_cdc_bridge/MAS.md`, `../M09_gpgpu_mem_cdc_bridge/datapath.md`, `../M09_gpgpu_mem_cdc_bridge/FSM.md`

![M09 GPGPU-to-Memory CDC Flow](svg/M09_gpgpu_mem_cdc_bridge_flow.svg)

[打开独立 Markdown](M09_gpgpu_mem_cdc_bridge_flow.md) | [打开 SVG](svg/M09_gpgpu_mem_cdc_bridge_flow.svg) | [查看 DOT 源文件](src/M09_gpgpu_mem_cdc_bridge_flow.dot) | [只读规格来源](../M09_gpgpu_mem_cdc_bridge/MAS.md)

## M10. M10 AXI Memory Fabric Flow

呈现 M09/M12 双主输入、Q_HIGH=4 forced-grant、AW-before-W gate、24-slot scoreboard、真实/合成终结与错误隔离。

**规格来源**：`../M10_axi_mem_fabric_2m1s/MAS.md`, `../M10_axi_mem_fabric_2m1s/datapath.md`, `../M10_axi_mem_fabric_2m1s/FSM.md`

![M10 AXI Memory Fabric Flow](svg/M10_axi_mem_fabric_2m1s_flow.svg)

[打开独立 Markdown](M10_axi_mem_fabric_2m1s_flow.md) | [打开 SVG](svg/M10_axi_mem_fabric_2m1s_flow.svg) | [查看 DOT 源文件](src/M10_axi_mem_fabric_2m1s_flow.dot) | [只读规格来源](../M10_axi_mem_fabric_2m1s/MAS.md)

## M11. M11 HIPI Endpoint Flow

呈现外部 PHY/gearbox、Packet/CN、PAIF/Flit、CRC9/ARQ/replay、RX dedup、4 TC queues，以及 bulk/control 双内部出口。

**规格来源**：`../M11_hipi_endpoint/MAS.md`, `../M11_hipi_endpoint/datapath.md`, `../M11_hipi_endpoint/FSM.md`

![M11 HIPI Endpoint Flow](svg/M11_hipi_endpoint_flow.svg)

[打开独立 Markdown](M11_hipi_endpoint_flow.md) | [打开 SVG](svg/M11_hipi_endpoint_flow.svg) | [查看 DOT 源文件](src/M11_hipi_endpoint_flow.dot) | [只读规格来源](../M11_hipi_endpoint/MAS.md)

## M12. M12 HIPI-to-Memory CDC Flow

呈现 AW/B/AR depth 16、W/R depth 128 的五通道异步 FIFO、burst owner 保持、epoch 检查与有界 drain。

**规格来源**：`../M12_hipi_mem_cdc_bridge/MAS.md`, `../M12_hipi_mem_cdc_bridge/datapath.md`, `../M12_hipi_mem_cdc_bridge/FSM.md`

![M12 HIPI-to-Memory CDC Flow](svg/M12_hipi_mem_cdc_bridge_flow.svg)

[打开独立 Markdown](M12_hipi_mem_cdc_bridge_flow.md) | [打开 SVG](svg/M12_hipi_mem_cdc_bridge_flow.svg) | [查看 DOT 源文件](src/M12_hipi_mem_cdc_bridge_flow.dot) | [只读规格来源](../M12_hipi_mem_cdc_bridge/MAS.md)

## M13. M13 HIPI Control CDC Flow

呈现 clk_hipi 侧 AW/W join、120-bit request mailbox、clk_sys 执行、51-bit response mailbox和双端 epoch correlation。

**规格来源**：`../M13_hipi_ctrl_cdc_bridge/MAS.md`, `../M13_hipi_ctrl_cdc_bridge/datapath.md`, `../M13_hipi_ctrl_cdc_bridge/FSM.md`

![M13 HIPI Control CDC Flow](svg/M13_hipi_ctrl_cdc_bridge_flow.svg)

[打开独立 Markdown](M13_hipi_ctrl_cdc_bridge_flow.md) | [打开 SVG](svg/M13_hipi_ctrl_cdc_bridge_flow.svg) | [查看 DOT 源文件](src/M13_hipi_ctrl_cdc_bridge_flow.dot) | [只读规格来源](../M13_hipi_ctrl_cdc_bridge/MAS.md)

## M14. M14 DRAM Stack Controller Flow

呈现 24R/8W 调度、地址规范检查、64-bank open-row、8×128-bit SECDED、TSV 命令、8-entry write completion 和 thermal/BIST 控制。

**规格来源**：`../M14_dram_stack_controller/MAS.md`, `../M14_dram_stack_controller/datapath.md`, `../M14_dram_stack_controller/FSM.md`

![M14 DRAM Stack Controller Flow](svg/M14_dram_stack_controller_flow.svg)

[打开独立 Markdown](M14_dram_stack_controller_flow.md) | [打开 SVG](svg/M14_dram_stack_controller_flow.svg) | [查看 DOT 源文件](src/M14_dram_stack_controller_flow.dot) | [只读规格来源](../M14_dram_stack_controller/MAS.md)

## M15. M15 MEM1G_4H DRAM Blackbox Flow

呈现 per-bank behavioral FSM、四层并行存储、读返回、写 durability completion、refresh collision/illegal command 与 BIST 模型。

**规格来源**：`../M15_dram_stack_blackbox/MAS.md`, `../M15_dram_stack_blackbox/datapath.md`, `../M15_dram_stack_blackbox/FSM.md`

![M15 MEM1G_4H DRAM Blackbox Flow](svg/M15_dram_stack_blackbox_flow.svg)

[打开独立 Markdown](M15_dram_stack_blackbox_flow.md) | [打开 SVG](svg/M15_dram_stack_blackbox_flow.svg) | [查看 DOT 源文件](src/M15_dram_stack_blackbox_flow.dot) | [只读规格来源](../M15_dram_stack_blackbox/MAS.md)

## M16. M16 JTAG TAP and Debug Gateway Flow

呈现 TAP IR/DR 流、32-bit depth-4 CDC mailbox、LOCKED deny、AXI-Lite gateway、TRST/epoch 中途事务 drain 与 FATAL。

**规格来源**：`../M16_jtag_tap_debug_gateway/MAS.md`, `../M16_jtag_tap_debug_gateway/datapath.md`, `../M16_jtag_tap_debug_gateway/FSM.md`

![M16 JTAG TAP and Debug Gateway Flow](svg/M16_jtag_tap_debug_gateway_flow.svg)

[打开独立 Markdown](M16_jtag_tap_debug_gateway_flow.md) | [打开 SVG](svg/M16_jtag_tap_debug_gateway_flow.svg) | [查看 DOT 源文件](src/M16_jtag_tap_debug_gateway_flow.dot) | [只读规格来源](../M16_jtag_tap_debug_gateway/MAS.md)

## M17. M17 Scan, OCC and MBIST Controller Flow

明确区分 scan-abort 的正常 ABORT_EXIT 与 MBIST mismatch 的 MBIST_FAIL_FATAL，并呈现 OCC capture 和 first-fault 地址保留。

**规格来源**：`../M17_dft_scan_mbist_controller/MAS.md`, `../M17_dft_scan_mbist_controller/datapath.md`, `../M17_dft_scan_mbist_controller/FSM.md`

![M17 Scan, OCC and MBIST Controller Flow](svg/M17_dft_scan_mbist_controller_flow.svg)

[打开独立 Markdown](M17_dft_scan_mbist_controller_flow.md) | [打开 SVG](svg/M17_dft_scan_mbist_controller_flow.svg) | [查看 DOT 源文件](src/M17_dft_scan_mbist_controller_flow.dot) | [只读规格来源](../M17_dft_scan_mbist_controller/MAS.md)

## M18. M18 Multidie Stack Test Wrapper Flow

呈现 6-die DWR、SCM、16-bit FPP framing 字典、TSV BIST 协调和 framing fatal 的两条授权退出。

**规格来源**：`../M18_multidie_stack_test_wrapper/MAS.md`, `../M18_multidie_stack_test_wrapper/datapath.md`, `../M18_multidie_stack_test_wrapper/FSM.md`

![M18 Multidie Stack Test Wrapper Flow](svg/M18_multidie_stack_test_wrapper_flow.svg)

[打开独立 Markdown](M18_multidie_stack_test_wrapper_flow.md) | [打开 SVG](svg/M18_multidie_stack_test_wrapper_flow.svg) | [查看 DOT 源文件](src/M18_multidie_stack_test_wrapper_flow.dot) | [只读规格来源](../M18_multidie_stack_test_wrapper/MAS.md)
