# GPGPU Chiplets — DFT Plan Seed

> Seed for downstream DFT insertion / pattern / coverage collateral。
> 当前所有 DFT claim = `architecture-target`；真实 compliance / coverage 需 insertion / pattern / BSDL / ICL / PDL evidence（OI-DFT-001..004 TBD-nonblocking）。

## 1. Test access hierarchy (5 separate paths; SYS-014/043)

| Path | Interface | Scope | Status |
|---|---|---|---|
| Package JTAG (IEEE 1149.1-style) | TCK/TMS/TDI/TDO/**TRST_n** (5-bit; per-signal directions: TCK/TMS/TDI/TRST_n = INPUT, TDO = OUTPUT; manifest: mas/interfaces/jtag.yaml; TRST_n is async active-low INPUT scoped to TAP controller only, does NOT release functional logic) (project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive ASAP7 flow; qualifier first-applied 2026-07-12 G3 Round B, subsequent occurrences in this file reference it) | TAP controller + boundary scan + lifecycle-gated debug gateway + instrument network | architecture-style (no compliance claim until BSDL/pattern) |
| Dedicated compressed scan port (8-bit) | test_mode/scan_clk/scan_enable/scan_in[7:0]/scan_out[7:0]/occ_capture/mbist_start/test_reset_n (22-bit total, frozen 2026-07-11 — was 21; test_reset_n scoped to DFT network only, NOT a functional reset; manifest: mas/interfaces/dedicated_dft.yaml) | 6 partitions × 16 internal chains, 16:1 nominal compression (architecture target, NOT measured — actual scan compression is ATPG/Modus-output-dependent, closes at production test), OCC at-speed capture | architecture-target |
| Embedded instrument network | JTAG data register access → scan ctrl / MBIST / stack BIST / HIPI PRBS / TSV test / fault snapshot | segment enable + access permission table | architecture-target |
| IEEE 1838-like multidie wrapper | per-die DWR + bypass + SCM + 16-bit project FPP (project-defined boundary-scan / die-stack test structure, NOT a foundry compliance certificate — full IEEE compliance is out of scope for this predictive PDK flow; see qualifier at Package JTAG row above) | pre/partial/full/post-package/board-level | architecture-like (no compliance claim) |
| Test reset | `trst_n / test_reset_n` | scoped to TAP/DFT network only；不替代功能 reset | authoritative |

## 2. JTAG instruction map (minimum set)

| Instruction | Lifecycle | Notes |
|---|---|---|
| BYPASS | all (safe) | always available |
| IDCODE | all (safe) | always available |
| SAMPLE_PRELOAD | TEST only | boundary scan sample |
| EXTEST | TEST only | boundary scan external test |
| HIGHZ | TEST only | high-impedance output |
| DBG_ACCESS | DEV (explicit auth-result); LOCKED = safe-status allowlist only | TCK-to-clk_sys async FIFO; ≤1 outstanding AXI-Lite |
| DFT_CTRL | TEST only | scan controller / OCC |
| MBIST_ACCESS | TEST only | MBIST controller |
| STACK_TEST_ACCESS | TEST only | IEEE 1838-like wrapper (project-defined, not IEEE compliance — see qualifier above) |
| HIPI_TEST_ACCESS | TEST only | PRBS / loopback / training |

**Rule**：destructive instructions 在 reset 后默认关闭；执行产生 audit event。TAP reset 与 system reset 独立。

## 3. Logic-die scan partitions (6)

1. GPGPU embedded-core wrapper（frozen core 作为 embedded core；无内部 scan collateral → wrapper boundary only + 显式从 denominator 排除 core internals）
2. GPGPU adapters + AXI4 data fabric
3. DRAM controller + TSV digital shell
4. HIPI protocol/link/logic-PHY digital
5. AXI4-Lite + CSR/management/security/RAS
6. JTAG/DFT infrastructure

**Targets**：stuck-at ≥99%、transition ≥90%（denominator 显式列出 blackbox / X-source / exclusion / clock-reset exclusion）。8 external compressed channels；partition target 16 internal chains；16:1 nominal compression；cross-domain chain 需 lockup element + explicit edge relation。

> **Evidence-boundary qualifier (2026-07-12 G3 Round B)**：stuck-at ≥99% 与 transition ≥90% 为 architecture target，NOT measured — closes post-synth + ATPG under a named coverage run (OI-PPA/DFT)。16:1 nominal compression 同样为 architecture target，NOT measured — actual scan compression 为 ATPG/Modus-output-dependent，closes at production test。

## 4. OCC + test clock

- 每个 functional ICG 有 test enable/bypass；at-speed launch/capture 由 OCC 用对应 500 MHz functional clock（不直接用 async scan_clk capture）
- scan shift ≤50 MHz（低速降功耗）；capture 在 functional 500 MHz
- scan shift / capture / MBIST / HIPI PRBS / TSV test 互斥编码；illegal combination → 立即停钟 + sticky fault

## 5. MBIST / repair

| Target | Pattern | Evidence required |
|---|---|---|
| Logic-die SRAM/FIFO/queue | March C-equivalent / checkerboard / walking 1-0 / address uniqueness | instance inventory; algorithm; pass/fail/address/syndrome; coverage |
| DRAM stack blackbox (64 bank layer-aware) | 同上 + refresh collision / ECC / scrub / spare-row remap | 64-bank coverage bitmap; first fail; repair manifest digest; post-repair retest |
| Wide-TSV slices | walking lane/pattern; stuck/open/short; base-die loopback; slice swap/repair | 8-slice × 128-bit coverage; fault injection matrix; repair/degrade status |
| HIPI 2.5D link | protocol loopback; remote loopback; PRBS10; lane repair; training/data check; CRC9/ARQ (no ECC10/FEC) injection | per-lane error counters; training state; retry/retrain evidence |

**Spare**：2 spare rows / bank；1 modeled spare TSV path / slice；BIRA computes a repair signature; BISR application assumes a fuse/NVM repair-delivery mechanism that is NOT yet instantiated on this predictive ASAP7 stack — repair signature generation is modeled, silicon repair delivery is a downstream OI；无 fuse/NVM 时 capability = modeled。

## 6. Multidie stack chain order (SYS-060)

`package_tap → logic_die → base_interface_die → data_die0 → data_die1 → data_die2 → data_die3 → TDO`。每 die wrapper 提供 bypass + die ID + boundary cells + SCM register + FPP participation control。任一缺失 die 由 bypass 保持 chain 可达。16-bit project FPP 用于并行 stack-pattern transport。

## 7. Test points (5)

pre-stack known-good-die model → base+logic partial stack → 逐层 incremental → full stack pre-package → post-package → board-level。每步记录 topology ID / die-presence bitmap / wrapper instruction / pattern set / result digest / failed interconnect。

## 8. Coverage denominator rule (SYS-058)

`coverage = hits / denominator`，denominator 显式列出：blackbox（frozen GPGPU core internals without internal scan collateral / DRAM storage array / TSV PHY）、X-source、untestable、clock/reset exclusion。禁止把 excluded 计入 denominator 制造虚高 coverage。

## 9. Open items

`OI-DFT-001..004` TBD-nonblocking：JTAG TAP/BSDL-like map、scan/OCC/ATPG insertion、MBIST/repair、multidie wrapper/SCM/FPP、patterns、coverage、collateral。在 dft_insertion_gate 关闭；当前 claim 保持 architecture-only。

## 10. Cross-references (MAS round sync)

- **Top-level pad list**: see `mas.json::io_ring[]` + `internal_signals_not_pads` — the 4 functional clocks + 4 functional resets are INTERNAL (M02), not pads (sync 2). DFT scan/MBIST/JTAG ports ARE pads (S + E sides).
- **F-04 MEM-SUSTAINED ↔ P1 decode check**: see `verif_plan_seed.md §9` + `mas.json::kpi_quantified.mem_sustained_vs_p1_decode_link_budget_check_F04` — orthogonal to DFT, but DFT bench must not invalidate the F-04 measurement window (scan/MBIST mutually exclusive with functional benchmark per §4 OCC discipline).
- **CDC-08 (scan_clk → functional)**: this is the DFT-only CDC entry; depth = na, verified by DFT DRC + OCC capture test + scan chain continuity (see `verif_plan_seed.md §8` CDC-08 row).
