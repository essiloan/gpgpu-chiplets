# GPGPU Chiplets — Design Notes & ADRs (bb-arch Phase 13)

> 本文件汇总开放问题与架构决策依据。ADR 在新增时需追加 ADR-N 编号 + status + context + decision + consequences。

## ADR-001: Single GPGPU logic die (no compute chiplet expansion)

- **Status**: accepted (frozen by user constraint + SYS-020)
- **Context**: 原始 chiplet 构想可能扩展为多 compute chiplet + peer mesh + NPU tile。当前 P0 stories15M / P1 SmolLM2-360M / 2 SM Ventus / 1 GiB DRAM / no-tapeout 目标共同指向单 logic die 推理闭环。
- **Decision**: 收敛为单 ASAP7 logic die，冻结复用一个 Ventus 2-SM GPGPU（raw top `GPU`），外包 `gpgpu_subsystem_wrapper`。删除 Compute Chiplet 0/N、NPU tile、peer mesh、compute-to-compute path、独立 SRAM/cache chiplet、independent memory/IO hub chiplet。
- **Consequences**: 验证空间、地址一致性、ID namespace、QoS、reset、RAS 矩阵显著简化。代价：泛化平台扩展性被推迟；重新考虑条件需 P1 bottleneck evidence + 新 architecture/profile revision。

## ADR-002: HIPI-only D2D, AXI-only profile, GB/T 46280.5 2.5D

- **Status**: accepted (frozen, SYS-023/034/054/064/065)
- **Context**: D2D 必须分四层（protocol / adapter / data link / PHY-package）规格；HIPI-only 是用户硬约束。
- **Decision**: 选用 GB/T 46280.2 AXI profile + .3 数据链路 + .5 2.5D PHY；不选 .4 2D；HAI / custom path / UCIe / BoW / AIB / CHI-C2C / CXL / PCIe 全部禁用为 baseline candidate。四类 `TC_CTRL/TC_WR/TC_RD/TC_RAS` 是项目调度分类，不重定义 CN/VC。
- **Consequences**: 避免 harness 误生成多协议 D2D；项目内部 policy 与标准事实必须分层；CPIF / replay buffer depth / package SI/PI 实现参数留为 `OI-HIPI-001..003` 待关闭。

## ADR-003: Four asynchronous 500 MHz functional domains (CLKPLAN_F0_500 sole)

- **Status**: accepted / frequency finalized (SYS-071..075)
- **Context**: 多时钟域 vs 单时钟域权衡；500 MHz / 1 GHz / 2 GHz 三档评估。
- **Decision**: 四个独立异步默认 500 MHz/2.0 ns 功能域（`clk_sys / clk_gpgpu / clk_mem / clk_hipi`），唯一 authoritative plan = `CLKPLAN_F0_500`；1/2 GHz = evaluated-not-selected；250 MHz SDR sideband、4 GHz DDR PHY blackbox、25 MHz JTAG、50 MHz scan 为独立辅助时钟；无 strap / CSR / runtime DVFS / live mux。
- **Consequences**: 同频不等于同步，必须全协议 CDC；MMMC 必须覆盖 functional / reset / clock-gated / sideband / PHY blackbox / scan / OCC 多 mode；任何频率变化需新 architecture/profile revision + full reset/reprovisioning + regenerated SDC/MMMC/KPI/CDC/RDC。

## ADR-004: DRAM as project-owned 3D stack blackbox (MEM1G_4H)

- **Status**: accepted / physical model-only (SYS-024/029/030/061/062/063)
- **Context**: ASAP7 无 DRAM bitcell/compiler/TSV/PHY；旧 `DRAM_AXI_VIP` 双 bank wrapper 不表达 3D stack/layer/TSV。
- **Decision**: `rtl/dram` 作为项目自有可整体重构 RTL/behavioral blackbox，目标固定为 1 base/interface + 4 × 256 MiB data die = 1 GiB、64 banks、1024-bit wide-TSV；logic-die controller + digital ECC/RAS/DFT shells 可综合；storage array + base/data die physical behavior + TSV/package 为 blackbox。不宣称 JEDEC HBM / Wide I/O 合规。
- **Consequences**: 容量、几何、地址映射、RAS/DFT 参数由 idea 冻结；项目可在 blackbox 内自由重构；real DRAM/TSV/package claim 需 product memory gate 证据。

## ADR-005: Software-managed non-coherent memory (no coherency / IOMMU / PASID)

- **Status**: accepted (SYS-006/007/008/032)
- **Context**: 单 GPGPU、外部 host、显式 model 加载、no-tapeout 目标不需要 coherency。
- **Decision**: baseline 采用 software-managed non-coherent accelerator-local memory；静态 address aperture；显式 buffer ownership（HOST_OWNED → DEVICE_OWNED → RESULT_READY）；cache maintenance 由外部 driver/runtime 负责；不实现 IOMMU/PASID/SVM/page-fault replay/coherent atomics/snoop/directory。
- **Consequences**: 验证矩阵简化；重新启用 coherency 需新 architecture version + HIPI 允许路径内定义。

## ADR-006: Dual physical fabric (1024-bit AXI4 2M×1S + 32-bit AXI-Lite 1M×2S)

- **Status**: accepted (SYS-022/047/051/055)
- **Context**: 合并 fabric 会扩大 1024-bit decode/mux 面积并阻塞 control plane。
- **Decision**: 物理 fabric 分离：1024-bit AXI4 `2M×1S`（GPGPU + HIPI bulk → DRAM controller）+ 独立 32-bit AXI-Lite `1M×2S`（HIPI-or-JTAG control ingress → GPGPU cmd CSR + system CSR）。不得合并为 2M×3S。每 1024-bit boundary 显式 register-slice/skid/queue/dual-clock-FIFO + latency budget；无 input-to-output combinational path。
- **Consequences**: control/status path 在 DRAM 饱和下仍可用；AW/W owner lock + BID/RID context + ID namespace 必须显式契约化；ID pool = GPGPU `0x00..0x0F` ≤16 + HIPI `0x10..0x17` ≤8，total OS ≤24。

## ADR-007: Capability advertisement rule (claim/evidence boundary)

- **Status**: accepted (SYS-043/056/074)
- **Context**: 端口/状态机/SVG 容易被误读为已实现/已签核。
- **Decision**: capability bit / architecture claim 仅在 implementation object + reproducible verification/report evidence 存在时启用；否则保持 `modeled / TBD / absent`。security/DFT/multidie/DRAM/package/clocking/power/performance/PPA 全适用。
- **Consequences**: JTAG/DFT/IEEE 1838 当前只能 architecture claim；real RoT/crypto 与 product memory/package signoff 推迟；OI-* ledger 是 claim promotion 的唯一路径。

## ADR-008: Ventus GPGPU frozen reuse (no core rearchitecture)

- **Status**: accepted (frozen, SYS-021/031, R-CORE-PARAM controlled-high)
- **Context**: raw `GPU` 不是 AXI-native top；harness 可能误通过修改 core 修复系统合同。
- **Decision**: 冻结复用服务器 `rtl/gpgpu`（287 模块，2 SM, 1 cluster, 8 warps/SM, 32 threads/warp）；允许确定性 Chisel→SystemVerilog 再生成；禁止 redesign / parameter override / 手工改写生成模块。允许修改 wrapper/adapter/CSR/顶层连接。
- **Consequences**: filelist digest / forbidden-path diff / parameter-override scan 为 G4_READY_FOR_RTL gate；R-ELAB-WIDTH 26 条 dynamic-index warnings 必须逐条证明 unreachable/benign；R-IVERILOG controlled-medium。

## Open issues for downstream stages

- **bb-mas**: 必须把本 arch_doc §2 的 18 module 展开为 `mas/M01..M18_*/` 5 文件 + `mas.json`（clock_domains 严格 4×500 MHz，io_ring 来自 top_level_interface_inventory，path_exceptions 来自 clock_reset_crossing_matrix + wide_datapath_pipeline_budget，cdc_waivers 必须为空或带 justification）。
- **bb-spec-review**: 重点审查 (a) CDC 完整性、(b) 1024-bit timing closure 风险、(c) address/ID 重叠、(d) DFT 可达性、(e) capability claim 是否越 evidence boundary、(f) R-AXI-CHANNEL / R-CTRL-INGRESS / R-CMD-ATOMIC / R-HIPI-REPLAY 高风险开放问题。
- **bb-create-sdc**: 消费 clock_domain_frequency_plan.yaml + multiclock_mmmc_scenarios.yaml；四域 2.0 ns + async clock groups + sideband/PHY/test clock 分离；architect never writes SDC。
- **bb-create-floorplan**: 消费 top_level_interface_inventory.yaml；io_ring 四边分配。
- **bb-check-cdc**: 消费 clock_reset_crossing_matrix.yaml；JasperGold CDC static + 协议断言 + reset/stale-response test。

## ADR-009: No-UVM verification (directed tests + SVA assertions + formal + Verilator coverage)

- **Status**: accepted (frozen by user constraint + idea/08 §Verification "UVM 体系过重"; A-level optimization)
- **Context**: 18 modules, 4 async clock domains, 9 CDC crossings, AXI4 channel-ownership invariants, atomic doorbell semantics, HIPI replay, 64-bank DRAM with ECC/refresh/scrub/repair, 6 E2E scenarios, 75 SYS requirements. Directed+assertions without UVM regression infra raises the risk of coverage holes, especially for SYS-044 (75/75 traceability closure).
- **Decision**: do NOT use UVM. Use directed tests + scoreboard + SVA assertions + JasperGold formal (for R-AXI-CHANNEL / R-CTRL-INGRESS / R-CMD-ATOMIC / R-HIPI-REPLAY / R-SRC-ID-REMAP / R-EXACTLY-ONCE) + Verilator 5.050 + `verilator_coverage` (line/branch/toggle/expr/fsm, IMC-free license-free path) + Xcelium cov_work when IMC available. Coverage closure strategy ties each SYS-namespace to coverage points (see `mas/verif_plan_seed.md §7`). Denominator policy explicitly excludes frozen GPGPU core internals (SYS-021/031).
- **Consequences**:
  - **Risk accepted**: no randomized regression sweeps, no virtual sequences, no built-in scoreboard reuse, no coverage-group-driven stimulus feedback automation. Coverage holes must be closed by a manual directed-test loop driven by Verilator coverage gaps.
  - **Mitigation**: JasperGold formal proves the high-risk invariants — stronger than UVM scoreboards for those specific properties. Directed tests enumerate 6 E2E scenarios + smoke tests with explicit preconditions/postconditions.
  - **Reversal condition**: if SYS-044 75/75 coverage closure is repeatedly blocked at verification stage by missing stimulus infrastructure, a new ADR may reintroduce a minimal UVM subset. This is a banned-feature-list change requiring ADR revision (not an inline edit).

## G0_ENTRY re-audit (arch-v2-g2-strict-rebuild, 2026-07-11)

| Check | Result |
|---|---|
| SYS-001..SYS-075 contiguous, no orphans | PASS (75/75 in requirement_traceability.yaml) |
| 4-domain 500 MHz CLKPLAN_F0_500 sole authoritative | PASS (SYS-071/072; 1/2 GHz evaluated-not-selected) |
| MEM1G_4H 1 GiB geometry | PASS (1 base/interface + 4 × 256 MiB, 64 banks, 1024-bit TSV) |
| HIPI-only D2D (no PCIe/UCIe/CXL) | PASS (SYS-023; banned list enforced) |
| P0 stories15M FP32 / P1 SmolLM2-360M W8 | PASS (frozen in workload_target_open_llm_profiles.md) |
| Address/ID spaces frozen | PASS (DPA bijection + ID pools 0x00..0x0F/0x10..0x17) |
| KPI envelope | PASS (all target-not-demonstrated) |
| PPA 80mm²/20W hard / 72mm²/18W target | PASS |
| DFT/security/package modeled-status discipline | PASS |
| parsed_idea.json schema-valid | PASS (design_name/protocols/target_freq_mhz/target_pdk present; asap7 enum; additionalProperties=true) |
| 99-workflow-entry-command.md reference | PASS (file EXISTS on disk; 3 references consistent: gpgpu-chiplets.md:41, 07-...:184, parsed_idea.json:267) |
| 3 SVG assets well-formed | NEEDS MAIN-AGENT BASH (XML parser check; Read shows embedded but cannot validate XML well-formedness) |
| Conflict-free same-priority norms | PASS (no intra-idea conflict found; idea precedence chain unambiguous) |

G0 verdict: PASS (with SVG XML well-formedness flagged for main-agent Bash verification).

## G2_ARCH strict-rebuild reconciliation log

| Defect | Resolution | Verification |
|---|---|---|
| #1 63-artifact completeness | 47 missing SYS files materialized; 10 existing upgraded (open_item_ledger, top_level_interface_inventory, REG/rdl, ID/address_map, ID/chiplet_id_map, arch_doc, data_flow, clock_reset_crossing_matrix) | present=63/missing=0/empty=0 |
| #2 99-workflow ref | STALE — file already exists; all 3 references consistent | Read confirmed |
| #3 M05 name | Canonical `system_csr` applied across arch_spec; mas-side alias `system_csr_debug_status` listed for MAS-round sync | Grep shows remaining mentions are intentional alias notes |
| #4 clock model | "Internal M02 root generators" frozen in system_architecture.md §6 + clock_generation_and_test_clock_contract.md; top_level_interface_inventory updated to direction:internal | mas-side io_ring sync listed for MAS-round |
| #5 ports | TRST_n frozen as top-level input (5-pin JTAG); irq frozen as top-level output (NOT optional); 4 functional resets internal; HIPI=264 bit, DFT=22 pin, JTAG=5 pin, DRAM TSV=2342 logical | top_level_interface_inventory.yaml schema_version=2 |
| #6 CDC depth=64 | Per-channel proof added to CDC-03 (AW/W/B/AR/R each, with depth formula + worst-case) | clock_reset_crossing_matrix.yaml CDC-03.per_channel_proof |
| #7 SDC semantics | async false_path vs WPB multicycle separation documented; no same-pair overlap proof; mas-side annotation listed for MAS-round | clock_reset_crossing_matrix.yaml sdc_semantics_separation_defect_7 |
| #8 traceability landing | All 75 owning_artifact paths now exist; all implementation_object use canonical module names | requirement_traceability.yaml 75/75 |
| #9 RDL generatable | REG/system_registers.rdl upgraded: frozen base/offset, field reset values, W1C/RO, doorbell atomicity, error/first-fault behavior, version fields | REG/system_registers.rdl |
| #10 no evidence_path:null/TBD | 9 evidence_path:null replaced with real paths + proof_of_no_rtl_impact; CDC-07 bare tbd values ledgered | open_item_ledger.yaml, clock_reset_crossing_matrix.yaml |
| #11 identity/profile | chiplet_identity_and_compatibility.yaml freezes all 13+ fields; user-arbitration table emitted for VENDOR_ID/DEVICE_ID/ARCH_VERSION lacking idea-basis | SYS/chiplet_identity_and_compatibility.yaml |

## Banned-feature checklist (for phase gate)

不得进入 MAS/RTL 的内容（SYS + idea/08 §明确删除/推迟）：
- 第二 GPGPU / Compute Chiplet N / NPU / peer path / independent SRAM/cache/memory-IO chiplet
- UCIe / BoW / AIB / CHI C2C / CXL / PCIe 作为 D2D 或 host attach
- coherent shared memory / snoop / directory / shared page table / full IOMMU / PASID / SVM / coherent atomics
- runtime DVFS / live clock switching / software frequency register / clock-plan strap / ordinary-logic clock mux / 1/2 GHz baseline build
- real 3D TSV PHY / JEDEC HBM PHY / Wide I/O compliance claim
- training/fine-tuning/backward/optimizer / dynamic batching / PagedAttention / multi-request serving / preemptive scheduling
- on-die host CPU / on-die OS/runtime
- full public-key secure boot crypto / product RMA lifecycle
- full UVM environment
- DRAM backdoor task 作为产品 ABI
- 修改 GPGPU core hierarchy/ports/parameters/microarchitecture
- 修改 DRAM blackbox 违反 4-data-die + base/interface、1 GiB、64 bank、model-only 合同
- 破坏性 JTAG/DFT 在非 TEST/authorized DEV lifecycle 执行
- placeholder port 作为 JTAG/IEEE 1838/ATPG coverage/known-good-die compliance 声明
