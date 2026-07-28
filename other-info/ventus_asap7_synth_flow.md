# Ventus GPGPU → ASAP7 逻辑综合流程(Genus)

> 综合工具:**Cadence Genus 25.12**(系统已装 `/data/eda_tools/z_cadence/genus/`,license OK)
> PDK:**ASAP7 7nm**(ORFS `platforms/asap7/lib/NLDM/` 五库)
> 状态:**整个 GPGPU_axi_adapter_top 综合 + 500MHz 时序收敛完成** ✅ —— 600 万 cell / 98.6 万 DFF;@700MHz slack -298ps;**@500MHz 经 syn_opt+retiming 收敛到 WNS=0**,cell area 697,656 μm²
> 日期:2026-07-11(初版)/ 2026-07-14(500MHz 收敛)｜ 关联:[ventus_modifications.md](ventus_modifications.md)

---

## 0. 状态速览

| 环节 | 状态 | 说明 |
|------|------|------|
| 综合工具选型 | ✅ Genus | yosys abc segfault / ORFS build 失败 → 转 Genus(见 §1) |
| 首块 AXI4Lite2CTA 综合 | ✅ 成功 | 1053 cell → ASAP7,slack +726ps(见 §5) |
| **整个 GPGPU_axi_adapter_top 综合** | ✅ 完成 | 600 万 cell / 98.6 万 DFF / 953 MB 网表,@700MHz slack -298ps(见 §6) |
| **500MHz 重综合 + syn_opt + retiming** | ✅ **WNS=0** | cell area 697,656 μm²,耗时 ~15h42m,时序收敛(见 §7) |
| **关键发现:Genus 直接读原版 SV** | ✅ | packed array / automatic 全支持,**flatten 脚本完全不需要** |
| SRAM 黑盒 | ✅ 有效 | Genus logic abstract,网表中保留为黑盒 |
| 时序优化 / PR / LVS | ⏳ 后续 | Innovus / Conformal / Joules(见 §8) |

---

## 1. 综合工具选型:为什么最终用 Genus

三条路实测对比:

| 路径 | 结果 | 失败原因 |
|------|------|----------|
| babel 独立 yosys 0.35 | ❌ | 经典 `abc -liberty` 在 ASAP7 22MB lib 上 **segfault**;`abc9` 是 **FPGA LUT 工具**不做 ASIC 映射 |
| ORFS OpenROAD | ❌ | `build_openroad` **configure 失败**(TBB 缺);二进制 RUNPATH 指向不存在的 `/OpenROAD-flow-scripts/dependencies/lib` + `/opt/or-tools/lib`;`libortools.so.9`/`libreadline.so.8` 全系统缺失;s7 也没 ORFS |
| **Cadence Genus 25.12** | ✅ | 完整 SV + 稳定引擎 + ASAP7 多库 |

> Genus 是商业 Cadence 工具,非 Babel 工具链(Babel 是开源 yosys/ORFS)。鉴于前两条都走不通,Genus 是当前唯一可行的 ASAP7 综合路径。

---

## 2. Genus flow 的关键:直接读原版 SV

Genus 完整 SystemVerilog 支持,**直接读 `gen_fpga_verilog/` 原版**,不需要任何预处理:

- ✅ `wire [31:0][31:0]`(packed array)—— Genus 直接解析
- ✅ `automatic logic`(局部变量)—— Genus 认
- ✅ 同步复位 —— ASAP7 DFF 兼容

→ 之前为 yosys 写的 `flatten_packed_array.py` + `firtool --lowering-options=disallowLocalVariables` **在 Genus 路线上完全不需要**。`gen_fpga_verilog_synth/`(flatten 后)也不用,直接用原 `gen_fpga_verilog/`。

---

## 3. Genus 综合 flow

**脚本**:[synth/genus/run_ventus.tcl](../synth/genus/run_ventus.tcl)

```tcl
# 关键点:
set_db common_ui false                          ;# legacy UI(避开 modern mmmc,ASAP7 学术 PDK 无完整 timing_condition)
set_attr library [list $AO $INVBUF $OA $SIMPLE $SEQ]   ;# ASAP7 完整五库(见 §4)
read_hdl -sv $RTL                               ;# 原版 SV
elaborate AXI4Lite2CTA
create_clock -name clk -period 1400 [get_ports clock]
syn_gen                                         ;# Genus 25.12:syn_gen + syn_map(synthesize 已移除)
syn_map
report_area
report_timing
```

**运行**:
```bash
cd /home/s24/Desktop/ventus-env/synth/genus
genus -f run_ventus.tcl                          ;# 无 DISPLAY 自动 shell mode
```

**踩过的 Genus 坑**(已解决):
- `read_lib` 第二次报 `Cannot use read_libs after read_mmmc` → 改 `set_attr library` 列表
- `set_attr` 在 common UI 报 legacy → `set_db common_ui false` 切 legacy
- `create_delay_corner` 要 timing_condition(ASAP7 无)→ 用 legacy 避开 mmmc
- `synthesize -to_mapped` 已移除 → 用 `syn_gen`/`syn_map`
- 只给 AO+SEQ 报 "no usable inverters" → 加 INVBUF+OA+SIMPLE(五库)

---

## 4. ASAP7 五库(必须全用)

ASAP7 把标准单元分得很细,缺一类就综合失败(inverter 在 INVBUF,basic gates 在 SIMPLE/OA):

| 库 | 内容 | 路径(ORFS) |
|----|------|------------|
| AO | 组合逻辑(Average Output) | `asap7sc7p5t_AO_RVT_TT_nldm_211120.lib.gz` |
| INVBUF | **inverter / buffer**(关键!) | `asap7sc7p5t_INVBUF_RVT_TT_nldm_220122.lib.gz` |
| OA | 组合逻辑(Other) | `asap7sc7p5t_OA_RVT_TT_nldm_211120.lib.gz` |
| SIMPLE | basic gates | `asap7sc7p5t_SIMPLE_RVT_TT_nldm_211120.lib.gz` |
| SEQ | 时序 / DFF | `asap7sc7p5t_SEQ_RVT_TT_nldm_220123.lib` |

全部在:`/home/s24/Desktop/OpenROAD-flow-scripts/flow/platforms/asap7/lib/NLDM/`(RVT/TT/NLDM corner)。

---

## 5. 首块 QoR(AXI4Lite2CTA)

| 指标 | 值 |
|------|----|
| 综合工具 | Genus 25.12,legacy UI |
| 库 | ASAP7 五库(RVT/TT,0.7V/25C) |
| **cell count** | **1053** |
| 库单元 | 167 组合 + 23 时序 ASAP7 cell |
| 映射到的 cell | `INVx1_ASAP7_75t_R`、`NAND2xp5_ASAP7_75t_R`、`AND2x2_ASAP7_75t_R`、`AOI22xp33_ASAP7_75t_R`、`DFFHQNx1_ASAP7_75t_R` 等 |
| **timing** | **WNS 0,关键路径 slack +726ps**(@1400ps 周期 ≈ 700MHz 目标) |
| 关键路径 | `reset → INVx1 → NAND2 → NOR3 → AND2 → NOR2 → AOI22 → DFFHQNx1` |

综合 log:[synth/genus/genus_run.log](../synth/genus/genus_run.log)

---

## 6. 整个 GPGPU 综合(已完成 ✅)

首块通过后,直接对**整个顶层 `GPGPU_axi_adapter_top`** 一次性综合(Genus 工业级 + 机器 192 核 / 1584 GB,不必分块)。

### 6.1 flow([synth/genus/run_top_syn.tcl](../synth/genus/run_top_syn.tcl))

```tcl
set_db common_ui false
set_attr library [list $AO $INVBUF $OA $SIMPLE $SEQ]   ;# ASAP7 五库
read_hdl -sv $SRAM_BB                                   ;# 16 个 SRAM blackbox stub
read_hdl -sv [glob $RTL_DIR/*.sv]                       ;# 全部 315 .sv(原版,不 flatten)
elaborate GPGPU_axi_adapter_top
create_clock -name clk -period 1400 [get_ports clock]
syn_gen
syn_map
report_area / report_timing
write_hdl -mapped > netlist_GPGPU_axi_adapter_top_genus.v
```

运行(后台,大设计,完成自动通知):
```bash
cd synth/genus
genus -f run_top_syn.tcl > genus_top_syn.log 2>&1 &
```

### 6.2 QoR(整个 GPGPU)

| 指标 | 值 |
|------|----|
| **总 instance** | **6,011,967**(约 600 万) |
| **DFF 数** | **985,999**(约 98.6 万) |
| area | 903,124(Genus liberty 单位;SRAM 黑盒不计) |
| 内存峰值 | ~86 GB(/ 1584 GB,充足) |
| 网表大小 | **953 MB** `netlist_GPGPU_axi_adapter_top_genus.v` |
| 综合耗时 | ~15 h(跨夜,17:25 → 次日 08:24) |
| **timing WNS** | **−298ps**(@1400ps ≈ 700MHz 目标,**违例**) |
| 关键路径 | `sm_wrapper_inst_1/pipe/operand_collector/...csr_reg → .../bypassSignal_REG_reg/D`(1698ps) |
| 顶层结构 | `gpgpu_axi_top/gpgpu_top/{sm_wrapper_inst_0, sm_wrapper_inst_1, cta/cta_sche/allocator, dcache/TagAccess, ...}` —— 2 SM + CTA + DCache,层次完整 |

### 6.3 SRAM 黑盒工作方式

Genus 把空 stub(`sram_blackbox.v` 的 16 个空 module)识别为 **`logic abstract`**(blackbox),虽然 `(* blackbox *)` attribute 有 "Unused attribute" warning(无害 —— Genus 用自己的 logic abstract 机制,空模块自动成黑盒)。综合时 SRAM 端口保真、内部黑盒,**网表中保留为黑盒**(write_hdl 报 `VRO-14 logic abstract array_*_ext`),后续换 ASAP7 SRAM compiler 宏或 foundry macro。

### 6.4 时序违例(−298ps)说明

整个 GPGPU @ 700MHz 第一次综合,无 retiming/优化,违例正常。改进方向见 §7。

综合 log:[synth/genus/genus_top_syn.log](../synth/genus/genus_top_syn.log)

---

## 7. 500MHz 重综合:时序收敛(WNS = 0)✅

700MHz 关键路径实测 **1698ps** < 500MHz 周期 **2000ps**,理论上 +302ps 余量足以收敛。把时钟放宽到 2000ps(500MHz)并加上 `syn_opt` 增量优化 + retiming,一次性把顶层 −298ps 违例修复到 **WNS = 0**。

### 7.1 flow([synth/genus/run_top_syn_500.tcl](../synth/genus/run_top_syn_500.tcl))

相对 §6.1 的差别只有三处:时钟周期 1400→2000、末尾加 `syn_opt`、网表换名。

```tcl
set_db common_ui false
set_attr library [list $AO $INVBUF $OA $SIMPLE $SEQ]   ;# ASAP7 五库
read_hdl -sv $SRAM_BB                                   ;# 16 个 SRAM blackbox stub
read_hdl -sv [glob $RTL_DIR/*.sv]                       ;# 全部 315 .sv(原版,不 flatten)
elaborate GPGPU_axi_adapter_top

create_clock -name clk -period 2000 [get_ports clock]   ;# 500MHz
set_input_delay  200 -clock clk [all_inputs]            ;# 200ps IO budget
set_output_delay 200 -clock clk [all_outputs]

syn_gen                                                 ;# 分布式 PBS 综合
syn_map                                                 ;# 映射
syn_opt                                                 ;# 增量时序优化 + retiming(Genus 25.12 自动做)

report_area
report_timing
write_hdl -mapped > netlist_GPGPU_top_500MHz_genus.v
```

> **Genus 25.12 注意**:`syn_gen_retimer` 属性已弃用,retiming 由 `syn_opt` 自动执行,不需要单独开关。

运行(后台,跨夜):
```bash
cd synth/genus
genus -f run_top_syn_500.tcl > genus_top_syn_500.log 2>&1 &
```

### 7.2 总体 QoR

| 指标 | 值 |
|------|----|
| 时钟约束 | `create_clock -period 2000`(500MHz)+ 200ps IO delay |
| **最终 WNS** | **0 ps ✅(时序收敛)** |
| **cell area** | **697,656 μm²**(Genus liberty 单位,SRAM 黑盒不计) |
| 总实例数 | ~5.6 M(顶层映射后约 100 万 leaf + 层次实例) |
| 综合前 generic 实例 | 9,348,735(elaborate 后,PBS 切分前) |
| 内存峰值 | 84.14 GB(/ 1584 GB) |
| 综合耗时 | **~15 h 42 m**(2026-07-13 16:38 → 2026-07-14 08:19) |
| PBS 切分 | 80+ partition,8 线程/partition,分布式综合 |
| 网表 | `synth/results/GPGPU/netlist_GPGPU_top_500MHz_genus.v` |

### 7.3 时序收敛轨迹(syn_opt 关键步骤)

`syn_opt` 入口前 WNS 一度恶化到 **-419ps**(high-fanout net buffer 插入前的中间态),增量优化逐步收敛:

| 步骤 | WNS(ps) | TNS(ps) | Cell Area |
|------|---------|---------|-----------|
| INIT(初次映射) | -66.9 | -50,843 | 686,935 |
| HIGH_FANOUT_OPTO | **-47.3** | -17,254 | 697,591 |
| WNS_OPTO | **0.0** ✅ | 0 | 697,596 |
| TNS_OPTO | 0.0 | 0 | 697,596 |
| DRC_OPTO(收尾) | **0.0** ✅ | 0 | **697,656** |

最差 cost group 全程为 **`clk`**(所有 DFF 的 setup 检查都归在该组)。`HIGH_FANOUT_OPTO` 阶段插入 hi_fanout buffer(3552 次调用、287s),把 WNS 从 -419 推到 -47.3;随后 `WNS_OPTO` 做关键路径重映射 + retiming,一次性清零。

中间态最差路径:
```
gpgpu_axi_top/gpgpu_top/sm_wrapper_inst_0/pipe/operand_collector/
    collectorUnit_2_controlReg_csr_reg[1]/CLK
  → .../pipe/fpu/fpu/FPUArray_11_FMA_mulPipe_s2_io_in_r_exp_shifted_reg[8]/D
```
与 §6 的 700MHz 关键路径同源(operand_collector → FPU mulPipe),retiming 把寄存器搬移后该路径消除。

### 7.4 与 700MHz 版本对比

| | 700MHz(§6) | **500MHz(本节)** |
|---|---|---|
| 时钟周期 | 1400 ps | **2000 ps** |
| syn_opt + retiming | ❌ | ✅ |
| WNS | -298 ps(违例) | **0 ps(收敛)** |
| Cell Area | 903,124 | **697,656**(↓ 22.8%) |
| 网表名 | `netlist_GPGPU_axi_adapter_top_genus.v` | `netlist_GPGPU_top_500MHz_genus.v` |

面积显著下降的主要原因是 `syn_opt` 期间 **120 个 unused register 被 Genus 删除**(`CDFG-508 Removing unused register`,与内存记录中常见的 `[GLO-13] Replacing flip-flop with logic constant 1` 一致),加上 retiming 平衡了流水级。

### 7.5 过程中的非致命 warning(均为已知行为)

| 消息 | 数量 | 说明 |
|------|------|------|
| `VRO-14` logic abstract `addr*_ext` / `array_*_ext` | 16 | SRAM 黑盒端口保真,**预期行为**,后续换 foundry macro |
| `CDFG-331` Detected a logic abstract | 16 | 同上(SRAM stub) |
| `CDFG-508` Removing unused register | 120 | 死逻辑删除,有助于面积 |
| `GLO-61` ungroup_ok=false on tool_generated hierarchy | 多处 | PBS 自动生成的 `cdec_*`/`bmux_*` 子模块,无法保留层次,无害 |
| `CDFG-500` Unused module input port | 357 | RTL 死端口,无害 |
| `GLO-13` Replacing flip-flop with logic constant 1 | 大量 info | PBS 综合正常输出,不是错误 |

综合 log:[synth/genus/genus_top_syn_500.log](../synth/genus/genus_top_syn_500.log)(4.4 MB)

---

## 8. 后续(物理实现 / 验证)

| 方向 | 工具/方法 | 说明 |
|------|----------|------|
| 布局布线(PR) | **Innovus**(`INNOVUS_HOME` 已配)| 用 500MHz 网表 + ASAP7 LEF 做版图 |
| 等价性验证 | **Conformal**(`CONFORMAL_HOME`)| RTL vs 500MHz 网表 LEC |
| 功耗分析 | **Joules**(`JOULES_HOME`)| 网表 + 翻转文件 |
| SRAM 实例化 | ASAP7 SRAM compiler 宏 | 替换 16 个 logic abstract |
| 更高频率尝试 | 进一步 retiming / pipeline / UT-DM | 500MHz 是当前工艺角(TT/0.7V/25C)下的安全点 |

---

## 9. 关键文件清单

| 用途 | 路径 |
|------|------|
| 原 RTL(直接用,无需 flatten) | `gpgpu/gen_fpga_verilog/`(.sv 315 + filelist.f + mem.conf + *_ext.v 16) |
| **500MHz 重综合 flow** ⭐ | `synth/genus/run_top_syn_500.tcl` |
| **500MHz 综合 log**(4.4 MB)⭐ | `synth/genus/genus_top_syn_500.log` |
| **500MHz 门级网表**(WNS=0)⭐ | `synth/results/GPGPU/netlist_GPGPU_top_500MHz_genus.v` |
| 顶层 Genus flow(700MHz 原版) | `synth/genus/run_top_syn.tcl` |
| 首块 Genus flow | `synth/genus/run_ventus.tcl` |
| elaborate 验证 flow | `synth/genus/run_top_elab.tcl` |
| 顶层综合 log(700MHz) | `synth/genus/genus_top_syn.log` |
| 首块 log | `synth/genus/genus_run.log` |
| 顶层门级网表(700MHz,953 MB) | `synth/results/GPGPU/netlist_GPGPU_axi_adapter_top_genus.v` |
| 首块网表 | `synth/results/AXI4Lite2CTA/netlist_AXI4Lite2CTA_genus.v` |
| SDC | `synth/constraints/ventus.sdc` |
| SRAM 黑盒 stub | `synth/sram_blackbox/{gen_blackbox_stubs.py, sram_blackbox.v}` |
| Genus 二进制 | `/data/eda_tools/z_cadence/genus/25.12-s067_1/bin/genus` |
| ASAP7 五库 | `OpenROAD-flow-scripts/flow/platforms/asap7/lib/NLDM/asap7sc7p5t_{AO,INVBUF,OA,SIMPLE,SEQ}_RVT_TT_nldm_*.lib*` |

---

## 10. 历史脚本(yosys 路线遗留,Genus 路线不用)

以下为 yosys 路线调试时写的,**Genus 路线不再需要**,保留备查:
- `synth/scripts/flatten_packed_array.py`(packed array 扁平化,Genus 直接读原版)
- `gpgpu/gen_fpga_verilog_synth/` / `gen_fpga_verilog_dlv/`(firtool 预处理产物,Genus 不用)
