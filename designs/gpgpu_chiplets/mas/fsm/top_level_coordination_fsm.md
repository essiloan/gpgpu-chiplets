---
title: "GPGPU Chiplets — Top-Level Coordination FSM"
type: microarchitecture-fsm
status: complete
created: 2026-07-11
updated: 2026-07-11
revision: "mas-v2-from-arch-v2-g2-strict-rebuild"
parent_authority: "../../arch_spec/workflow.md, ../../arch_spec/SYS/system_activity_interface_matrix.yaml"
language: zh-CN
---

# GPGPU Chiplets — Top-Level Coordination FSM

> 本文件汇总顶层协调状态机。四类独立 state model + 三类顶层协调 FSM（ingress ownership / launch-doorbell commit / fault containment）的完整规则在 `arch_spec/workflow.md §2` 与 `arch_spec/SYS/system_activity_interface_matrix.yaml`。
> Per-module FSM 在各自的 `mas/M##_*/FSM.md` 展开（rtl 阶段细化）；本文件只描述顶层协调。

## 1. Three+one independent state models (SYS-037)

| Model | States | Encoding | Owner module |
|---|---|---|---|
| Security lifecycle | `TEST / DEV / LOCKED` | 2-bit | security_policy_agent (M04) |
| System activity | `RESET / EARLY_MGMT / INITIALIZING / OPERATIONAL / DEGRADED / RECOVERY` | 3-bit | local_system_controller (M03) |
| HIPI link | `RESET / SIDEBAND_ALIVE / PROFILE_CHECK / TRAINING / READY / RETRAIN / FATAL` | 3-bit | hipi_endpoint (M11) |
| HIPI link power (orthogonal) | `U0` only (baseline); U1/U2 not-implemented-not-advertised | n/a | hipi_endpoint (M11) |

**Separation rule**：三类 + link-power 正交；不可合并为单一 `state` 字段；per-state interface-availability 表在 `system_activity_interface_matrix.yaml`。

## 2. Boot state machine (M03 + M02 + M04 + M11 协调)

见 `arch_spec/workflow.md §2` 的 Mermaid `stateDiagram-v2`。摘要转移：

```mermaid
stateDiagram-v2 {
    [*] --> RAW_POR : por_n assert/deassert
    RAW_POR --> POWER_GOOD : por_n deassert (async, M02 samples)
    POWER_GOOD --> CLOCK_GOOD : ref_clk 25 MHz valid (M02 PLL/VCO blackbox lock)
    CLOCK_GOOD --> RESET_RELEASED : M02 reset sync per-domain release (sys→hipi→mem→gpgpu fixed order, SYS-073)
    RESET_RELEASED --> POLICY_START : security_policy_agent reads lifecycle strap
    POLICY_START --> LC_DECODE : auth-result computed (TEST/DEV/LOCKED)
    LC_DECODE --> CTRL_READY : ctrl_ingress_mux enables HIPI or JTAG owner per lifecycle
    CTRL_READY --> SEC_READY : security_policy_agent enables aperture firewall
    SEC_READY --> SB_TRAINING : hipi_endpoint starts sideband (clk_hipi_sb 250 MHz)
    SB_TRAINING --> PROFILE_MATCH : identity/profile/ABI/build/capability exchange; fail-closed mismatch
    PROFILE_MATCH --> D2D_TRAINING : PHY init; lane training; deskew; repair/degrade
    D2D_TRAINING --> DRAM_INIT : dram_stack_controller runs BIST/repair/ECC init
    DRAM_INIT --> DRAM_CHECK : 64-bank coverage bitmap check; repair manifest digest
    DRAM_CHECK --> FW_DENY : default-deny firewall active
    FW_DENY --> HOST_READY : HIPI link READY + system activity OPERATIONAL
    HOST_READY --> LAUNCH_ENABLED : gpgpu_subsystem_wrapper out of reset, scoreboard clear
    LAUNCH_ENABLED --> VENTUS_RELEASE : first launch_doorbell accepted
    VENTUS_RELEASE --> OPERATIONAL : kernel completion path live
    OPERATIONAL --> RECOVERY : fault (recoverable)
    RECOVERY --> OPERATIONAL : drain + epoch bump OK
    OPERATIONAL --> LOCKED_FAIL_STOP : fault (unrecoverable / security violation)
}
```

**Reset release order (SYS-073, binding on M02)**：`ref_clk valid → clk_sys alive + rst_sys_n release → profile/identity lock → clk_hipi_sb alive → clk_hipi alive + rst_hipi_n release → sideband training → clk_mem alive + rst_mem_n release → DRAM repair/BIST/init → clk_gpgpu alive + rst_gpgpu_n release → data-plane enable`。

## 3. HIPI link FSM transitions (M11)

| Current | Event | Next | Data plane | Actions |
|---|---|---|---|---|
| RESET | sideband_alive | SIDEBAND_ALIVE | off | latch local ID/strap; detect remote presence; open minimal status CSR |
| SIDEBAND_ALIVE | profile_check_ok | PROFILE_CHECK | off | exchange identity/profile/ABI/build/capability; fail-closed match |
| PROFILE_CHECK | training_start | TRAINING | off | PHY/model init; lane training; deskew; repair/degrade decision |
| TRAINING | ready | READY | allowed by system_activity + security | management ready first |
| READY | degrade/retrain | RETRAIN | off or drain-only | block new data; drain/poison outstanding; preserve mgmt/status |
| RETRAIN | recovered | READY / PROFILE_CHECK | off until recovery | link state preserved |
| Any | fatal | FATAL | off | latch cause; block data; request scoped recovery |

## 4. Buffer ownership FSM (SYS-048/053; launch/doorbell 协调)

| Current | Event | Next | Side effects |
|---|---|---|---|
| HOST_OWNED | host fence + launch_doorbell | DEVICE_OWNED | unique launch_sequence; reject further HIPI bulk R/W |
| DEVICE_OWNED | completion matching sequence | RESULT_READY | drain outstanding; cancel/poison on timeout |
| DEVICE_OWNED | fault + drain | RESULT_READY (faulted) | only diagnostics + read-only regions exposed; never as valid inference output |
| RESULT_READY | host readback fence | HOST_OWNED | ownership returned to host |

**Doorbell commit rule (R-CMD-ATOMIC, R-EXACTLY-ONCE)**：doorbell 是唯一 commit point。duplicate transport sequence / doorbell → 返回 cached completion 或 explicit duplicate error，**绝不产生第二次 DRAM/CSR/launch side effect**。torn descriptor / busy write / stale completion → fail-closed。此不变量由 JasperGold formal `duplicate_doorbell_no_second_side_effect` 与 `completion_correlated_to_one_launch` 证明（见 `verif_plan_seed.md §7.3`）。

## 5. ctrl_ingress_mux ownership FSM (M06)

| Current | Event | Next | Notes |
|---|---|---|---|
| NO_OWNER | HIPI control request | HIPI_OWNER | normal operation |
| NO_OWNER | JTAG request + (TEST or DEV auth-result) | JTAG_OWNER | LOCKED only safe-status allowlist |
| HIPI_OWNER | quiescent point + JTAG request + auth | (switch) | only at AXI-Lite quiescent: no outstanding R/W, no half-transaction, response consumed |
| JTAG_OWNER | quiescent point + release | HIPI_OWNER or NO_OWNER | same quiescent rule |

**Rule (R-CTRL-INGRESS)**：任一时刻最多一个 active owner；切换过程禁止 silent drop / duplicate write / cross-owner response。此不变量由 JasperGold formal `exactly_one_active_owner` / `switch_only_at_AXIL_quiescent` / `LOCKED_safe_status_only` 证明。

## 6. Fault containment FSM (SYS-039/057; M04 + M03 + M14 协调)

| Current | Event | Next | Actions |
|---|---|---|---|
| NOMINAL | correctable ECC / single transient | NOMINAL | increment correctable counter; first-fault record if first; no functional impact |
| NOMINAL | uncorrectable ECC / poison / aperture violation | DEGRADED | first-fault record; poison affected line; security_policy_agent eval |
| NOMINAL | temp_warn (M14 thermal) | DEGRADED | M14 issues throttle; M03 sets DEGRADED activity state |
| DEGRADED | temp_crit or repeated uncorrectable | RECOVERY | stop new allocation; drain/poison outstanding; freeze launch_doorbell |
| DEGRADED | fault clears + manual ack | NOMINAL | counters retained; first-fault retained |
| RECOVERY | drain OK + epoch bump | OPERATIONAL | reset_epoch monotonically bumped; stale responses = stale/fatal |
| RECOVERY | drain timeout (>= watchdog) or security violation | LOCKED_FAIL_STOP | all data plane off; only diagnostics + read-only regions; only cold POR can exit |
| Any | security violation (auth-result = DENY on locked instruction / aperture) | LOCKED_FAIL_STOP | latch cause; block all data; audit event |

**Containment rule**：DEGRADED 与 RECOVERY 不可暴露 valid inference output（faulted result only diagnostics）；LOCKED_FAIL_STOP 不可由 warm reset 解除（只能 cold POR + auth）。此规则由 SVA `faulted_result_never_valid_inference_output` 与 `locked_fail_stop_only_cold_por_exit` 监督。

## 7. CDC reset epoch FSM (M02 + 每个 CDC bridge)

每个 dual-clock / async-req-resp bridge（M09/M12/M13/M16）维护一个 monotonic reset_epoch。`por_n` 异步 assert → 所有 bridge drain → epoch bump → release。Reset-with-outstanding 测试（`cdc02_reset_drain` 等 9 条 SVA）证明 stale response 在 epoch 边界后被判 stale/fatal。

---

**本顶层协调 FSM 文件与 `arch_spec/workflow.md §2` / `system_activity_interface_matrix.yaml` 双向对齐。Per-module FSM 在 rtl 阶段 `bb-rtl-coder` 写到 `mas/M##_*/FSM.md`。**
