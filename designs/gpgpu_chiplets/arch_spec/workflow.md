---
title: "GPGPU Chiplets — Workflow (operational scenarios + phase gates + verification strategy)"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-11
revision: "workflow-v1"
parent_authority: "arch_doc.md"
current_gate: G2_ARCH
next_gate: G3_MAS
target_pdk: asap7
flow: cadence
scope: chip
language: zh-CN
---

# GPGPU Chiplets — Workflow

> 本文件随 `arch_doc.md` + `data_flow.md` 冻结 G2_ARCH。内容涵盖：(1) 6 条端到端 operational scenario；(2) boot state machine；(3) G0..G4 phase gate；(4) verification strategy；(5) downstream-tool 流程标注（Cadence）。

## 1. End-to-end operational scenarios (SYS-038/048)

每条 scenario 在 `SYS/system_operational_scenarios.md` 必须给出 precondition / sequence / observable events / timeout / rollback / postcondition / test ID。Baseline 一次只允许一个 active launch。

### 1.1 Cold boot & compatibility check

| Phase | Sequence | Observable / pass |
|---|---|---|
| 1. POR | `por_n` async assert all resets; release locally in order | `BOOT_STATUS=RAW_POR` readable via JTAG/sideband |
| 2. Reference | `ref_clk` 25 MHz valid | `REF_CLK_ALIVE` |
| 3. Mgmt domain | `clk_sys` 500 MHz alive + `rst_sys_n` release | `MGMT_ALIVE`; `local_system_controller` + `security_policy_agent` + `system_csr` 可读 |
| 4. Sideband | `clk_hipi_sb` 250 MHz alive; `clk_hipi` 500 MHz alive + `rst_hipi_n` release | `SIDEBAND_ALIVE` |
| 5. HIPI profile | endpoint → SIDEBAND_ALIVE → PROFILE_CHECK（identity/profile/ABI/build/capability exchange，fail-closed mismatch） | `PROFILE_MATCH` or `PROFILE_MISMATCH` (data plane stays disabled, mismatch cause exposed) |
| 6. Training | endpoint TRAINING → READY (lane repair / deskew decision) | `LINK_READY` |
| 7. DRAM init | `clk_mem` 500 MHz alive + `rst_mem_n` release; DRAM repair/BIST/init (MBIST March-C, BIRA→BISR manifest load, quick scrub) | `MEM_INIT_OK`; ECC status clear |
| 8. GPGPU release | `clk_gpgpu` 500 MHz alive + `rst_gpgpu_n` release; firewall default-deny | `GPGPU_READY` |
| 9. Data plane enable | activity state `OPERATIONAL`; management/status/CSR 全可读 | `SYSTEM_OPERATIONAL`; doorbell 接受 launch |

**Fail-closed**：任一 clock not alive / freq mismatch / reset not released / CDC bridge not initialized / profile mismatch / init BIST timeout → data plane firewall 持续 deny；`first_fault_record` 记录原因。

### 1.2 Model provisioning (UC-02; `TC_WR`)

host 写 shadow descriptor → 显式 fence → `HOST_OWNED → DEVICE_OWNED`。host 经 HIPI bulk 对固定 DRAM aperture 发起显式 AXI W；每次 outstanding ≤8；INCR ≤16 beats；禁止跨 4 KiB / aperture / ownership boundary。provisioning 完成 = host 计算 checksum/status 与预期一致；否则 fault path (decode/firewall/link)，禁止部分成功后静默 launch。

### 1.3 Single versioned kernel launch (UC-03; `TC_CTRL`)

host 填 shadow descriptor → doorbell atomic commit（descriptor_complete ∧ system_operational ∧ no_active_launch 才接受）→ atomically snapshot shadow → active descriptor。duplicate doorbell / replay 永不产生二次 side effect。illegal field / busy / duplicate sequence / timeout → deterministic error code（无 torn / 半提交）。

### 1.4 Decode execution (UC-04; GPGPU → adapter → AXI → DRAM)

GPU 经 `io_out_a_0/io_out_d_0` 发起 1024-bit A/D；adapter + scoreboard + CDC + fabric + DRAM controller 维持 source/ID、mask、layer/bank、backpressure、error semantics。`inst_cnt_0/1` + `cycle_cnt` 前进；watchdog 未触发；response 全部归属正确 requester。timeout / poison / protocol error → drain/cancel + fault record。

### 1.5 Completion & result visibility (UC-05)

GPU `io_host_rsp` → wrapper completion → status/completion record → explicit fence → buffer ownership `DEVICE_OWNED → RESULT_READY` → host readback。host 必须看到 matching launch_sequence、completion code、result buffer。stale/mismatched completion 被拒绝；fault code 可追踪到 launch。

### 1.6 Drain / cancel / reset recovery & relaunch (UC-06)

stop new work → drain outstanding → cancel/poison on timeout → scoped reset（`reset_epoch++`）→ 清除 allowed sticky state → re-check profile → relaunch。recovery timeout 升级为 fatal，要求更高层 reset。无 orphan response / 旧 completion 泄漏 / stale late response（视为 stale/fatal）。

## 2. Boot state machine (merged view)

详细在 `SYS/boot_lifecycle_security.md`。

```mermaid
stateDiagram-v2
    [*] --> RAW_POR: por_n assert
    RAW_POR --> POWER_GOOD: local_power_good
    POWER_GOOD --> CLOCK_GOOD: clk_sys alive (500 MHz)
    CLOCK_GOOD --> RESET_RELEASED: rst_sys_n release (sync)
    RESET_RELEASED --> POLICY_START: local_policy_model_start
    POLICY_START --> LC_DECODE: lifecycle_decode (TEST/DEV/LOCKED)
    LC_DECODE --> CTRL_READY: local_controller_ready
    CTRL_READY --> SEC_READY: debug_security_policy_ready
    SEC_READY --> SB_TRAINING: sideband_training (clk_hipi_sb 250 MHz)
    SB_TRAINING --> PROFILE_MATCH: HIPI_profile_config_match
    PROFILE_MATCH --> D2D_TRAINING: D2D_data_training
    D2D_TRAINING --> DRAM_INIT: clk_hipi 500 MHz ready
    DRAM_INIT --> DRAM_CHECK: DRAM_controller_init
    DRAM_CHECK --> FW_DENY: DRAM_quick_check_or_scrub + firewall_default_deny
    FW_DENY --> HOST_READY: external_host_ready
    HOST_READY --> LAUNCH_ENABLED: launch_doorbell_enabled
    LAUNCH_ENABLED --> VENTUS_RELEASE: Ventus_release (clk_gpgpu 500 MHz alive + rst_gpgpu_n release)
    VENTUS_RELEASE --> OPERATIONAL
    OPERATIONAL --> RECOVERY: fault / drain / cancel
    OPERATIONAL --> LOCKED_FAIL_STOP: fatal
    RECOVERY --> OPERATIONAL: scoped reset + re-check
    RECOVERY --> LOCKED_FAIL_STOP: timeout escalate
```

## 3. Architecture phase gates (SYS + idea/07)

| Gate | Required input | Required output/evidence | Fail condition |
|---|---|---|---|
| G0_ENTRY | 主文档 + 领域文档 + profile + 3 SVG + parsed_idea.json | schema valid; SYS-001..075 连续无缺号; 63 required artifacts; 4-domain 500 MHz selected profile 与 ancillary 一致; SVG XML/render 有效 | 任一投影不一致 |
| G1_PRD | accepted entry | PRD.md（scope/non-goals/KPI/claim boundary） | 恢复 mixed 2M×3S / 非 HIPI / 独立 compute / 未授权 core edit |
| **G2_ARCH**（本 gate） | reviewed PRD | 63 required SYS/ID/REG artifacts; interface inventory; 所有 contract | wildcard interface / bare TBD / TBD 无 owner / address 或 ID overlap / clock-domain owner 缺失 / standard-profile 混淆 |
| G3_MAS | internally aligned arch_spec | `mas.md/mas.json`、FSM/datapath/verif/DFT seeds; 4×500 MHz clock/reset domains; CDC bridge depth; sideband/PHY/test timing scenarios; DRAM geometry/address/test; JTAG instruction map | module/port/clock/reset/freq-profile/CDC/width/stack/test 与 arch_spec 不一致 |
| G4_READY_FOR_RTL | reviewed MAS + traceability | `.handoff/ready-for-rtl.md` 列出 frozen GPGPU tasks / authorized DRAM-blackbox tasks / blocked TBD | GPGPU core drift / DRAM stack contract drift / orphan SYS / claim 超证据 |

## 4. Verification strategy (seed → expanded by bb-mas + bb-create-verif-plan)

> Cadence 流程标注：functional = Xcelium `xrun` + Verilator 5.050 (IMC-free coverage path); lint = slang 11 + JasperGold checklint; CDC/RDC = JasperGold CDC; SVA formal = JasperGold; LEC = Conformal; STA = Innovus integrated timing; power = Innovus rail-analysis.

| 层 | 方法 | 关键覆盖 |
|---|---|---|
| Unit | directed + SVA + random valid; Verilator lint/sim | adapter scoreboard; source/ID remap; burst 合法; ECC; refresh; firewall deny |
| Integration | directed scenario + scoreboard | 6 条 E2E scenario (§1); dual-fabric AW/W owner; BID/RID routing; CDC bridge reset epoch |
| System | cold-boot-to-recovery regression; compatibility fail-closed; performance microbench | profile mismatch; HIPI replay/duplicate; thermal throttle; reset-with-outstanding; stale response |
| Coverage (IMC-free) | Verilator 5.050 + `verilator_coverage` → test_report.json (license-free) 或 Xcelium cov_work (primary) | line/branch/toggle/expr/fsm + SYS-044 requirement trace |
| Formal | JasperGold SVA proof + CDC/RDC | AW/W owner lock; BID/RID context; descriptor atomicity; exactly-once side effect; CDC static |
| Lint | slang 11 (license-free authoritative) → JasperGold checklint | combinational loop; undriven; width; PORTSHORT/MULTIDRIVEN |
| Physical | Genus / Innovus / Innovus-integrated-timing / Innovus rail-analysis / Conformal LEC / Innovus verify_drc + verifyConnectivity | timing/MMMC; area; power; DRC/connectivity; LEC |
| Performance | reproducible benchmark harness (SYS-069) | TTFT/ITL/TPS distribution; bytes/token; trace-derived budget; KPI profile-tagged |

**6 类必做 smoke**：reset、host command、GPGPU mem R/W、DRAM bank select、HIPI CSR、error injection、backpressure、capacity limit（idea/08 §Verification）。

## 5. Downstream Cadence tool mapping (for synthesis / PD / signoff stages)

| arch_spec concern | downstream skill | engine |
|---|---|---|
| Clock/reset / CDC contract | `bb-check-cdc` | JasperGold CDC (primary); Verilator lint fallback |
| Clock plan / MMMC / SDC | `bb-create-sdc` | derived from `SYS/clock_domain_frequency_plan.yaml` + `multiclock_mmmc_scenarios.yaml` |
| IO ring / floorplan | `bb-create-floorplan` | derived from `SYS/top_level_interface_inventory.yaml` + `io_pinout`-equivalent |
| RTL lint | `bb-check-lint` | slang 11 (auto advisory) → JasperGold checklint authoritative |
| Synthesis | `bb-invoke-genus` | Genus 25.12 (PLE, multi-VT, ASAP7) |
| P&R + STA + rail + DRC + LEC | `bb-invoke-innovus` / `bb-invoke-quantus` / `bb-invoke-voltus` / `bb-invoke-conformal` | Innovus 25.12 (integrated timing/QRC/rail/verify_drc/verifyConnectivity) + Conformal LEC 25.20 |
| Functional sim + coverage | `bb-invoke-verilator` / `bb-invoke-xcelium` | Verilator 5.050 + verilator_coverage (IMC-free) / Xcelium 26.03 cov_work |
| Formal | `bb-invoke-jaspergold` | JasperGold 2026.03 |

## 6. Change control (SYS + idea/08)

修改频率 / topology / protocol / ID namespace / outstanding budget / fabric shape / DRAM stack geometry / claim boundary 任一 → 新 architecture/profile revision + full reset/reprovisioning + regenerated SDC/MMMC/KPI/CDC/RDC + 全量 idea/parsed_idea.json/SVG 同步（architecture_change_atomic_update_required）。Documentation-only change 只更新 metadata 与受影响 Markdown，不改写 SVG。

## 7. Capability advertisement rule (cross-cutting)

A capability bit / architecture claim 仅在 implementation object + reproducible verification/report evidence 存在时启用；否则保持 `modeled / TBD / absent`。适用于：security、JTAG、DFT、multidie、DRAM、package、clocking、power、performance、PPA（PRD §9）。

---

**workflow.md 随 `arch_doc.md` 一同冻结 G2_ARCH。下游 `bb-mas` 以三件套为种子展开 `mas/{fsm,datapath,verif_plan_seed.md,dft_plan_seed.md}` 与每模块 5 文件。**
