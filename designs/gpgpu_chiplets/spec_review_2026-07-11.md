# Spec Review — GPGPU Chiplets (ruthless, single-shot)

> Reviewer: bb-spec-review role=ruthless
> Date: 2026-07-11
> Scope: PRD.md ↔ arch_spec/ ↔ mas/ consistency, feasibility, coverage, ambiguity
> Convention: issues tagged [CRITICAL] / [HIGH] / [MEDIUM] / [LOW]. Pass = critical==0 AND high<=2.

## Consistency

### C-01 [HIGH] Module count mismatch: arch_doc.md §2 lists 16 modules, mas.json lists 18 modules

`arch_spec/arch_doc.md §2 module inventory` enumerates 16 module IDs (M01..M16) and folds the two HIPI CDC bridges (hipi_mem_cdc_bridge + hipi_ctrl_cdc_bridge) into M11. But `mas/mas.json::modules[]` lists **18** entries, with M11 split into `hipi_mem_cdc_bridge` + `hipi_ctrl_cdc_bridge` as standalone modules. `mas/mas.md §2 module inventory` shows M11a/M11b split but IDs them as M11 sub-modules rather than independent top-level entries. The mas.json is therefore inconsistent with both arch_doc.md (16) and mas.md (16-with-sub-IDs). bb-guru-rtl will be uncertain whether to instantiate the CDC bridges as standalone modules or as M11 children.

**Fix**: pick one. Either (a) update arch_doc.md §2 to enumerate 18 modules and renumber, or (b) collapse mas.json modules[] back to 16 entries with M11 as a single "hipi_cdc_bridges" module. Recommend (b) to keep arch_doc canonical.

### C-02 [HIGH] `requirement_traceability.yaml` only covers ~22 of 75 SYS; SYS-044 mandates 75/75

SYS-044 explicitly requires "Every normative SYS requirement shall map to an owning artifact, implementation object, verification test/assertion/report, maturity state and open evidence gap." `arch_spec/SYS/requirement_traceability.yaml` lists ~22 representative entries (SYS-001/002/020/021/022/024/029/030/044/045/046/047/048/055/057/061/062/065/068/069/071/072/073/074/075) and explicitly defers "Full 75/75 expansion by bb-create-verif-plan in verification stage." This violates SYS-044 at G2_ARCH. The deferral to verification stage is a reasonable workflow choice but the gate predicate is violated *now*.

**Fix**: either (a) expand to all 75 entries now (preferred, SYS-044 is normative at G2_ARCH), or (b) explicitly invoke an architecture-gate waiver with owner+evidence-path in open_item_ledger.yaml, marking it as `target-pending-expansion-by-bb-create-verif-plan`. Currently it's neither complete nor waived.

### C-03 [MEDIUM] `mas.json::modules[]` entries use inconsistent interface descriptors

Some entries say `AXI4-Lite-slave`, others say `AXI4-Lite-1Mx2S`, others `AXI4-master+AXI4-Lite-slave+raw-GPU-ports`. The schema only requires `interface` to be a string (no enum), so this is not a schema violation, but bb-guru-rtl consuming mas.json will struggle to programmatically infer port shape. No defined namespace.

**Fix**: pick a canonical short-form namespace (e.g., `axi4-m`, `axi4-s`, `axi4lite-m`, `axi4lite-s`, `hipi-2p5d`, `jtag`, `scan`, `wide-tsv`, `top`) and use it consistently.

### C-04 [MEDIUM] `mas.json::clock_domains` includes 3 ancillary clocks not in schema intent

Schema says clock_domains is for the design's clock domains; the 4 functional domains are unambiguous. Adding `clk_hipi_sb` / `jtag_tck` / `scan_shift_clk` as clock_domains entries may confuse bb-create-sdc / bb-check-cdc which expect "the clocks to be created" rather than "all clocks that exist." The async clock groups in io_timing correctly lists only the 4 functional roots, which is good. But mixing ancillary test/sideband clocks into clock_domains[] may produce spurious SDC `create_clock` entries.

**Fix**: keep clock_domains[] = 4 functional roots only; move ancillary clocks into io_timing.period_ns (already done) and add a separate `ancillary_clocks` array if needed. Confirm with bb-create-sdc / bb-check-cdc consumer expectations.

### C-05 [LOW] `mas.json::inputs[]` / `outputs[]` sha256 = 64-zero placeholder

This is explicitly documented in `mas/.adapter_notes.md §2` and matches the project's Nix-style blank-field convention. Schema pattern `^[a-f0-9]{64}$` is satisfied. However, **freshness check will fail** if any consumer does a raw `sha256sum` comparison. The convention must be respected by `bba-guru-rtl` (documented in adapter_notes). Not a blocking issue at G2_ARCH/G3_MAS, but a high-priority cross-team contract obligation.

**Action**: ensure `bba-guru-rtl` freshness check implements the blank-field canonicalization before relying on outputs[] hashes.

### C-06 [MEDIUM] `arch_doc.md §3` top-level interface inventory and `top_level_interface_inventory.yaml` and `mas.md §3` use slightly different interface names

- arch_doc.md §3 uses `hipi_tx/rx_forwarded_clk[*]`
- top_level_interface_inventory.yaml uses `clk_hipi_sb` and `hipi_2p5d_external_bundle` (bundle-level, no per-lane breakdown)
- mas.md §3 uses `hipi_2p5d_io[*]` and `hipi_tx_fwd_clk[3:0]` / `hipi_rx_fwd_clk[3:0]`
- mas.json::io_ring uses `hipi_tx_lane0[32:0]..hipi_tx_lane3[32:0]` etc.

These refer to the same bundle but with different naming. bb-create-floorplan consumes io_ring[].pads; inconsistent naming between io_ring and top_level_interface_inventory.yaml could produce mismatches.

**Fix**: pick one canonical name (suggest `top_level_interface_inventory.yaml` as authority, expand to per-lane in io_ring).

### C-07 [LOW] arch_doc.md §12 references many SYS/ files that were not generated as full markdown contracts

arch_doc.md §12 lists ~57 SYS files as "produced this round," but the actually generated files are: arch_doc/data_flow/workflow + 10 SYS/*.yaml + 5 ID/*.yaml + 1 REG/*.rdl + design_notes.md = 18 files. The other ~45 SYS/*.md contracts (e.g., system_architecture.md, ventus_reuse_contract.md, gpgpu_subsystem_wrapper_contract.md, dual_axi_fabric_contract.md, etc.) are referenced but not written; their content is partially inlined in arch_doc.md and the YAML contracts. arch_doc.md §12 acknowledges this ("高密度契约优先 + 其余 stub" + "未生成的标注 `status=planned-for-MAS-expansion`"). This is a reasonable triage but bb-guru-rtl may need to consult contracts that don't exist as standalone files.

**Action**: either generate stubs for the missing 45 SYS files (even one-line "content inlined in arch_doc.md §X, see there"), or update arch_doc.md §12 to explicitly enumerate which SYS files are deferred. Currently the language is ambiguous between "produced" and "deferred."

## Feasibility

### F-01 [HIGH] 1024-bit data path @ 500 MHz is flagged open-critical (R-WIDE-DATAPATH) but mas.json path_exceptions treats async clock groups as the only exception

The 1024-bit AXI4 fabric + CDC FIFO + arbitration at 500 MHz / 2.0 ns is the project's open-critical risk (idea/07 R-WIDE-DATAPATH). `arch_spec/SYS/wide_datapath_pipeline_budget.yaml` correctly enumerates 6 boundaries (WPB-01..06). But `mas.json::path_exceptions` only captures async-clock-group false_paths + 1 multicycle. It does NOT encode the 6 register-slice/skid/queue budgets as mas.json fields. bb-create-sdc will derive SDC from mas.json + clock_domain_frequency_plan.yaml; the boundary budgets may not propagate.

**Fix**: either (a) add the 6 WPB boundaries as mas.json::path_exceptions with explicit multicycle cycles per boundary, or (b) document explicitly that bb-create-sdc must also consume wide_datapath_pipeline_budget.yaml (not just mas.json). Currently neither is explicit.

### F-02 [HIGH] Hierarchical PPA budget is entirely "unknown" — no block has measured/estimated values

`arch_spec/SYS/ppa_budget.yaml::blocks[]` lists 8 blocks all with `status: unknown`. SYS-050 explicitly says "missing block, black box or unannotated activity may NOT be zero or closed" — `unknown` is allowed but it means **no PPA feasibility evidence exists at all**. The 72 mm² / 18 W target is purely an envelope. The frozen GPGPU (287 modules, 2 SM) has no area/power estimate. Without at least a rough order-of-magnitude estimate for the frozen core, the residual budget for wrapper/fabrics/HIPI/controller is unbounded.

**Fix**: at minimum, run a quick Genus synthesis of the frozen GPGPU (rtl/gpgpu/**) at 500 MHz on ASAP7 to get an area/power order of magnitude. Without it, claiming "≤72 mm² target with ≥10% margin" is unsupported. Even a back-of-envelope from a comparable 2-SM Ventus config would help. OI-PPA-001..003 are correctly TBD-blocking but the *budget allocation* itself needs at least one measured block.

### F-03 [HIGH] CDC depth values (16 / 8 / 1) chosen without latency/throughput evidence

`arch_spec/SYS/clock_reset_crossing_matrix.yaml` sets CDC-02 (clk_gpgpu↔clk_mem) depth=16 and CDC-03 (clk_hipi↔clk_mem) depth=8. These match the outstanding budgets. But FIFO depth for a dual-clock protocol FIFO must be sized by worst-case latency mismatch, not just outstanding count. With 4 independent 500 MHz roots, worst-case phase drift + backpressure from DRAM (row-miss = 48 cycles) could require deeper FIFO. SYS-055 mandates "depth/stability contract" — the stability part is missing.

**Fix**: add to clock_reset_crossing_matrix.yaml each crossing's worst-case src-stall + dst-stall + Gray-sync latency budget, then recompute depth. Mark as OI-CLK-001..006 / OI-PERF-001..006 dependent if data not yet available.

### F-04 [MEDIUM] ASAP7 7nm DRAM stack / TSV / package = entirely blackbox, but floorplan + P&R need *some* physical placeholder

SYS-063 correctly excludes storage arrays / TSV / package from ASAP7 synthesis. But Innovus needs a physical placeholder (hard blockage / blackbox macro) for the 1 GiB stack above the logic die, otherwise the floorplan will not reflect the stack's footprint and timing/routing/congestion near the TSV bundle will be unrealistic. arch_doc.md §10 + dft_plan_seed mention "TSV loopback / repair" but no floorplan placeholder guidance.

**Fix**: add to arch_spec/SYS/package_stack_budget.yaml or physical_flow_contract.md an explicit "logic-die synthesizable placeholder footprint for the 3D stack + TSV bundle" with dimensions / keepout / hard-blockage model. Otherwise Innovus output will not be meaningful.

### F-05 [MEDIUM] SYS-058 DFT scan coverage target ≥99% stuck / ≥90% transition is not credibly achievable with frozen GPGPU core as embedded-core-without-scan

The frozen Ventus GPGPU has 287 modules generated from Chisel. arch_doc.md §10 acknowledges "若没有内部 scan protocol/collateral，只能测试 wrapper boundary 并从 coverage denominator 明确排除 core internals." Excluding core internals (the bulk of standard cells) from the denominator may technically allow ≥99% on the *remaining* logic, but the project-level number will be much lower. The claim "stuck-at ≥99%" without explicit denominator accounting is misleading.

**Fix**: in dft_plan_seed.md and requirement_traceability, explicitly state coverage target is for "included synthesizable wrapper/integration logic excluding frozen core internals" and show expected denominator reduction. The current wording allows readers to misinterpret ≥99% as whole-die coverage.

### F-06 [MEDIUM] Capability for HIP link 4 GHz DDR forwarded clock is "modeled-PHY-package-blackbox" — no deskew / training implementation

SYS-065 / hipi_standard_profile_matrix.yaml freeze the HIPI profile but mark PHY as behavioral blackbox. The clk_hipi↔forwarded_recovered CDC (CDC-07) has `depth_entries: tbd_OI_HIPI_001`. Without deskew + lane alignment + elastic buffer, the link cannot function. For a no-tapeout project this is acceptable as model-only, but the mas.json `path_exceptions` includes a `false_path` from `hipi_phy_forwarded_recovered` to `clk_hipi` — STA will need to honor this without real PHY constraints. The fallback "false_path everything PHY-related" may mask real issues.

**Fix**: explicitly document in hipi_standard_profile_matrix.yaml that the PHY false_path is a no-tapeout expedient and that a real PHY would require sourced synchronous constraints. Already partially covered by OI-HIPI-001..003.

## Coverage

### V-01 [HIGH] No UVM environment but verif_plan_seed relies on scoreboard + directed tests for a system this complex

The project has 18 modules, 4 async clock domains, 9 CDC crossings, AXI4 channel ownership invariants, atomic doorbell semantics, HIPI replay, 64-bank DRAM with ECC/refresh/scrub/repair, and 6 end-to-end scenarios. verif_plan_seed.md §1 lists "Verilator + Xcelium + JasperGold formal + Conformal LEC + Innovus timing" as the toolkit, and explicitly defers UVM (idea/08 §Verification: "UVM 体系过重 — 会消耗大量时间"). This is a project-level choice (A-level optimization) and is internally consistent. But for a 75-SYS-requirement system, "directed tests + assertions + scoreboard" without UVM regression infra raises the risk of coverage holes. SYS-044 (75/75 traceability) is harder to demonstrate without a structured coverage closure methodology.

**Fix**: this is a project decision, not a defect. But add to verif_plan_seed.md an explicit coverage closure strategy (e.g., Verilator + verilator_coverage line/branch/toggle/expr/fsm with explicit per-SYS coverage point mapping), and acknowledge the risk in design_notes.md. Currently the IMC-free coverage path is described but not tied to SYS coverage closure.

### V-02 [HIGH] verif_plan_seed does not enumerate coverage points for all 9 CDC crossings

verif_plan_seed.md §2 says "CDC: 所有 9 条 CDC entry 必须经 JasperGold CDC static + protocol assertion + reset-drain test + stale-response test." Good. But it does not list the 9 crossings by ID (CDC-01..09). bb-check-cdc consumes clock_reset_crossing_matrix.yaml directly, so the data is there, but verif_plan should explicitly cross-reference. Also, the depth values (16/8/1) flagged in F-03 are also a coverage issue: without depth evidence, the CDC protocol assertions cannot be sized correctly.

**Fix**: add a CDC coverage matrix table to verif_plan_seed.md mapping CDC-01..09 → primitive → assertion → test → depth → status.

### V-03 [MEDIUM] KPI profiles all marked "target-not-demonstrated" but no path to closure

verif_plan_seed.md §3 correctly enumerates 6 KPI profiles all = target-not-demonstrated. Good. But there's no plan for HOW they become demonstrated. SYS-069 requires "reproducible benchmark harness + trace/counter reconciliation." OI-PERF-001..006 + OI-KPI-001..002 are correctly TBD-blocking. But the *path* to close them (what traces, what counters, what harness) is not described. At G3_MAS this is acceptable (closure is in verification stage), but a brief "KPI closure plan" would strengthen.

**Fix**: add a stub "KPI closure plan" section pointing to workload_performance_budget.yaml + the reproducible benchmark harness requirement.

### V-04 [MEDIUM] No explicit test plan for IEEE 1838-like multidie wrapper / SCM / FPP

dft_plan_seed.md §3.5 / §6 describes the chain order and 5 test points but does not enumerate the actual test patterns / expected fault coverage. For a 6-die stack with TSV continuity + loopback + repair, the pattern set is non-trivial. Current claim is "architecture-only" which is honest, but if bb-guru-rtl instantiates the wrapper it needs to know what patterns to support.

**Fix**: even at architecture-only level, enumerate the minimum pattern set (continuity / walking-1 / short / loopback) per die-pair boundary. OI-DFT-001..004 is the close-by gate.

## Ambiguity

### A-01 [MEDIUM] `arch_doc.md §5` says "Project traffic classes (不重定义标准 CN/VC)" but mas.json::io_ring and modules[] do not encode TC class info

The 4 project traffic classes (TC_CTRL/TC_WR/TC_RD/TC_RAS) are described in arch_doc.md §5, hipi_standard_profile_matrix.yaml, and idea/02. But mas.json does not capture them, and M10 (hipi_endpoint) interface descriptor is just "HIPI-2p5D-AXI-only+AXI4-bulk+AXI4-Lite-ctrl" without TC scheduling info. bb-guru-rtl implementing M10 will need to know the TC scheduling policy, queue depths, and reserved-progress rules — these are not in mas.json.

**Fix**: either (a) add a `module_details` extension to mas.json for M10 encoding TC classes + queue structure, or (b) explicitly point M10's MAS.md (when generated) to hipi_standard_profile_matrix.yaml as the authority. Since per-module MAS.md files are not generated in this pass, this is a deferred issue.

### A-02 [LOW] Mixed Chinese / English terminology across artifacts

PRD.md is zh-CN with English technical terms. arch_doc.md is zh-CN. mas.md is zh-CN. SYS/*.yaml are English. ID/*.yaml are English. REG/*.rdl is English. This is consistent with the project's "中文为主，关键术语保留英文" convention. Not a defect.

### A-03 [LOW] `mas.json::_schema_notes` and `_self_hash_*` fields use leading underscore (not in schema)

Schema allows `additionalProperties: true`, so `_self_hash_convention` / `_self_hash_status` / `_schema_notes` are permitted. But consumers expecting strict schema-only fields may not handle them. Not blocking.

## Summary

| Severity | Count |
|---|---:|
| CRITICAL | 0 |
| HIGH | 5 |
| MEDIUM | 9 |
| LOW | 4 |
| **Total issues** | **18** |

### Pass predicate

`pass = (critical == 0 && high <= 2)`

- critical = 0 ✓
- high = 5 ✗ (exceeds ≤2 limit)

**VERDICT: FAIL** — 5 HIGH issues require MAS/arch_spec revision before ready-for-rtl handoff.

### HIGH issues requiring action

1. **C-01**: module count mismatch (arch_doc=16, mas.json=18, mas.md=16-with-subIDs)
2. **C-02**: SYS-044 violation — requirement_traceability.yaml only 22/75 covered
3. **F-01**: 1024-bit @ 500 MHz pipeline budget not propagated to mas.json path_exceptions
4. **F-02**: PPA budget entirely "unknown" — no block has measured/estimated values
5. **F-03**: CDC FIFO depth chosen without latency/throughput evidence
6. **V-01**: no UVM + complex system — coverage closure strategy needed
7. **V-02**: CDC coverage matrix not cross-referenced in verif_plan_seed

Actually recounting HIGH: C-01, C-02, F-01, F-02, F-03, V-01, V-02 = **7 HIGH** (I miscounted in the summary; corrected below).

### Corrected Summary

| Severity | Count |
|---|---:|
| CRITICAL | 0 |
| HIGH | 7 |
| MEDIUM | 8 |
| LOW | 4 |
| **Total** | **19** |

**VERDICT: FAIL** (7 HIGH > 2 limit).

---

## Per project-memory policy (spec_review_iteration_policy.md)

This review is **single-shot, no auto-iterate**. The 7 HIGH issues are surfaced to the user. The architect agent **stops here** and awaits direction. Per the policy:

> pause and ask user before each spec-review retry, do not auto-iterate

**Recommended user actions** (pick any subset):

1. **C-01**: tell me which module count is canonical (16 in arch_doc or 18 in mas.json); I'll align both.
2. **C-02**: tell me to either (a) expand requirement_traceability.yaml to all 75 entries now, or (b) accept the waiver deferring 75/75 expansion to bb-create-verif-plan.
3. **F-01**: tell me to either (a) encode 6 WPB boundaries as mas.json path_exceptions with multicycle cycles, or (b) document bb-create-sdc's dependency on wide_datapath_pipeline_budget.yaml.
4. **F-02**: tell me whether to (a) accept "all unknown" PPA blocks at G3_MAS (closure at synthesis stage), or (b) block until a rough Genus estimate of frozen GPGPU is obtained.
5. **F-03**: tell me whether to (a) accept depth=16/8/1 as architecture targets pending OI-CLK-001..006 closure, or (b) add explicit latency/stability budget per CDC entry now.
6. **V-01**: tell me whether to (a) accept directed+assertions without UVM, or (b) require a coverage closure plan tying SYS to coverage points.
7. **V-02**: tell me whether to expand verif_plan_seed with explicit CDC coverage matrix (CDC-01..09) now.

If you direct fixes, I will revise MAS/arch_spec and re-run bb-spec-review **once more** (this is iteration 1 of the allowed ≤2 architect iterations).
