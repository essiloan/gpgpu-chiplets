# Ventus GPGPU 软件仿真栈与硬件架构映射

本文系统梳理 Ventus GPGPU 软件仿真栈（`ventus-env/`）的全部组件，并逐一说明它们与实际硬件（`ventus-gpgpu/`，Chisel RTL）的对应关系。目标读者：在容器内复现/调试 Ventus 仿真、需要把"软件行为"对应到"硬件周期"的工程师。

> 配套文档：`doc/eda/docker-ventus-setup.md` 描述如何实例化 `humber186/ventus:base-latest` 容器并把工程挂进去。本文聚焦仿真栈本身。

---

## 1. 概览：硬件 ⇄ 软件总览图

```
┌─────────────────────────────────────────────────────────────────┐
│  User OpenCL C kernel (rodinia / testcases / 自编)              │
└──────────────────────────────┬──────────────────────────────────┘
                               │ clBuildProgram
┌──────────────────────────────▼──────────────────────────────────┐
│  ocl-icd  →  POCL  (libpocl.so)                                 │
│    POCL_DEVICES=ventus, OCL_ICD_VENDORS=libpocl.so              │
└──────────────────────────────┬──────────────────────────────────┘
                               │ vt_* driver API
┌──────────────────────────────▼──────────────────────────────────┐
│  host driver  (libauto_select_driver.so + 各后端 .so)           │
│  ┌─────────┬───────────┬────────────┬─────────┬───────────────┐ │
│  │ spike   │ rtlsim    │ cyclesim   │ gvm     │ ptx (sbtsim)  │ │
│  └────┬────┴─────┬─────┴──────┬─────┴────┬────┴────┬──────────┘ │
└───────┼──────────┼────────────┼──────────┼─────────┼────────────┘
        │          │            │          │         │
   ┌────▼────┐ ┌───▼────┐ ┌─────▼─────┐ ┌──▼──┐ ┌────▼─────┐
   │ spike   │ │ Chisel │ │  C++/SC   │ │GVM  │ │  PTX→    │
   │ ISA sim │ │ RTL →  │ │ 周期仿真  │ │参考 │ │ Ventus   │
   │ (RISC-V │ │ Veril- │ │ (含 Ramu- │ │模型 │ │ 翻译器   │
   │ +Ventus)│ │ ator   │ │  lator)   │ │     │ │          │
   └─────────┘ └────────┘ └───────────┘ └─────┘ └──────────┘
        │          │            │          │
        └──────────┴────────────┴──────────┘
                       ↓
            实际 Ventus GPGPU 硬件
       (CTA scheduler + N×SM + L2 + host-if)
```

**核心抽象**：宿主机 OpenCL 调用 → POCL 把 OpenCL C 编译成 Ventus ELF → `vt_*` driver API 提交 kernel → 一个可替换的 device 后端执行（spike / rtlsim / cyclesim / gvm / ptx）。后端只是"用什么精度仿真"的差别，对上层完全透明。

---

## 2. 硬件架构（`ventus-gpgpu/`）

### 2.1 顶层参数（`ventus-gpgpu/ventus/src/top/parameters.scala:7-9`）

| 参数 | 默认值 | 含义 |
|------|--------|------|
| `num_sm` | 2 | 片上 Shader Multiprocessor 数量 |
| `num_warp` | 8 | 每个 SM 内并发 warp（流水线槽）数 |
| `num_thread` | 32 | 单 warp 内 SIMD lane 数 = 硬件线程束宽度 |
| `num_vgpr` | 128·num_warp = 1024 | 每 SM 的 VGPR（向量 GPR）槽位 |
| `num_sgpr` | 256·num_warp = 2048 | 每 SM 的 SGPR（标量 GPR）槽位 |
| `sharemem_size` | 128 KB | 每 SM 的共享内存（LDS） |
| `WF_COUNT_MAX` | num_warp | 单 workgroup 可用 warp 上限 |

### 2.2 线程层次

```
Kernel (grid)
└── WorkGroup (CTA, max 1024³)            ← CTA scheduler 调度单元
    └── Warp / Wavefront (32 threads)     ← 硬件执行单元，PC 共享
        └── Thread (SIMD lane)            ← 单 lane 占用一个 VGPR 通道
```

- **CTA Scheduler**（`ventus/src/cta/cta_scheduler.scala`）：从 host 接收 workgroup，按 SM 资源（VGPR/LDS/warp 槽）占用情况分发到 SM。
- **Warp Scheduler**（`ventus/src/pipeline/warp_schedule.scala:18`）：SM 内 round-robin 选 ready warp；scoreboard 跟踪寄存器依赖。
- **SIMT Stack**（`ventus/src/pipeline/SIMT_STACK.scala:28`）：`ipdom_stack` 处理控制流发散/汇合（branch join），mask per-lane active。

### 2.3 SM 内流水线（`ventus/src/pipeline/pipe.scala:77`）

| 单元 | 功能 |
|------|------|
| `valu` | 向量 ALU，SIMD lane 并行 |
| `fpu` | 浮点（FADD/FMUL/FDIV 等） |
| `mul` | 向量乘法器 |
| `sfu` | 特殊函数（div / sqrt） |
| `lsu` | Load/Store，处理 per-lane 地址 |
| `tensorcore` | 矩阵乘加速（MMA） |

### 2.4 内存层次

| 层级 | 配置 | 文件 |
|------|------|------|
| L1I（指令） | 每 SM 私有 | `L1Cache/L1CacheParameters.scala:33` |
| L1D（数据） | 256 组 × 2 路 × 32 字/行，4 MSHR | 同上 |
| LDS（共享内存） | 128 KB/SM，`LDS_BASE=0x7000_0000` | `top/parameters.scala` |
| L2 | 64 组 × 16 路，包含式 | `L2cache/Parameters.scala:99` |
| DDR（仿真模型） | Ramulator / spike 内置 | `cyclesim/ramulator.cpp` |

### 2.5 ISA 与自定义指令

- **基础**：RV32I + RV32F（`pipeline/Instructions.scala:17`）
- **GPU 自定义**：
  - `BARRIER` / `BARRIERSUB`：warp 同步
  - `ENDPRG`：程序结束
  - 矩阵 MMA（与 `ventus_mma.h` 对应）
  - vector shuffle（与 `ventus_shuffle.h` 对应）
- **自定义 CSR**（`pipeline/CSR.scala:29`）：

| 地址 | 名字 | 含义 |
|------|------|------|
| 0x800 | `threadid` | lane 在 warp 内 ID |
| 0x801 | `wg_wf_count` | 本 CTA 内 warp 数 |
| 0x802 | `wf_size_dispatch` | warp size（=32） |
| 0x804 | `wg_id` | workgroup ID |
| 0x806 | `lds_base_dispatch` | 本 CTA 的 LDS 基址 |
| 0x808–0x80a | `wg_id_x/y/z` | workgroup 维度索引 |

### 2.6 Host ⇄ Device 接口（`ventus/src/top/GPGPU_top.scala:153`）

- `host_req` / `host_rsp`：DecoupledIO，传递 workgroup metadata（kernel ID、wg id、维度、kernel binary base）
- AXI4-Lite slave（32-bit）：MMIO 控制、CSR 写入、doorbell
- Host driver 通过 `vt_upload_kernel_buffer` / `vt_run` 把 workgroup 推入 `host_req`

### 2.7 GVM（GPGPU Verification Model）

GVM 是**软件参考模型**，给 RTL 仿真做逐指令 cross-check。
- 启用方式：RTL `GVM_ENABLED` 参数（`build-ventus.sh:263-267` 的 `gvm.mk`）
- 接口（`gpgpu/sim-verilator/gvm_dpic.cpp` + `spike/gvmref/gvmref_interface.h:69-107`）：
  - `GvmDutCta2Warp` — 软件 warp ID ↔ 硬件 warp ID 映射
  - `GvmDutInsnDispatch` — 每指令派发事件
  - `GvmDutXReg` / `GvmDutVReg` — 标量/向量寄存器值比对
- 编译产物：`install/lib/libVentusGVM.so`、`libVentusGVM-{withcache,nocache}.so`、`libgvmref.so`

---

## 3. 软件栈分层（`ventus-env/`）

### 3.1 编译依赖顺序（`build-ventus.sh:500-573`）

```
systemc ──► cyclesim
llvm ─────► libclc, pocl, driver, OpenCL-CTS
spike ────► driver, gvm, rodinia, testcases
ocl-icd ──► pocl
gpgpu/rtlsim ──► driver
gvm ──► driver
sbtsim ──► driver (ptx)
```

### 3.2 各层详解

#### LLVM fork（`llvm/llvm/lib/Target/RISCV/`）
在标准 RISC-V 后端基础上添加 Ventus 子集，把 OpenCL C 编译成 Ventus ELF。
- `VentusInstrInfo.td` — Ventus 指令定义，**含 divergent/uniform 标记**（同一指令在 VGPR/SGPR 上语义不同）
- `VentusInstrInfoV.td` — 向量指令 pattern
- `VentusRegisterInfo.td` — VGPR / SGPR 寄存器域分离
- `VentusSIMTInterference.cpp` — SIMT 寄存器分配干涉图（防止 lane 间变量串扰）
- `VentusMMAUtils.cpp` — 矩阵乘加速指令 lowering
- `VentusPromoteAlloca.cpp` — `alloca` → VGPR 提升（短生命周期本地变量不下 LDS）
- `VentusCallingConv.td` — Ventus ABI：kernel 参数走 SGPR，per-lane 变量走 VGPR
- 调用方式（`build-ventus.sh:186-187`）：`clang --target=riscv32 -mcpu=ventus-gpgpu`

**对应硬件**：divergent/uniform 对应 SIMT lane mask；VGPR 对应 32-lane SIMD；MMA 对应 tensorcore；CSR 写入对应 host 写入的 workgroup metadata（§2.5）。

#### libclc（`llvm/libclc/riscv32/`）
OpenCL 内建函数的实现，**链接到每个 kernel ELF 里**。
- `ventus.h:26-45` — CSR_TID / CSR_KNL / CSR_LDS 等 CSR 地址常量（与硬件 §2.5 一致）
- `workitem/get_global_id.cl` 等 — `get_global_id()` → 自定义 CSR 读
- `workgroup/barrier.cl` — `barrier(CLK_LOCAL_MEM_FENCE | CLK_GLOBAL_MEM_FENCE)` → `BARRIER` 指令
- `crt0.S` — kernel 入口，设置栈、读 CSR、调用用户 kernel

**对应硬件**：CSR 读 = `threadid`/`wg_id`；barrier = SIMT stack push + BARRIER 指令。

#### ocl-icd（`ocl-icd/`）
OpenCL ICD loader，按 `OCL_ICD_VENDORS` 找 `libpocl.so` 并转调用。
- `env.sh` 设：`OCL_ICD_VENDORS=$VENTUS_INSTALL_PREFIX/lib/libpocl.so`
- **不涉及硬件**，纯用户态转发层。

#### POCL（`pocl/lib/CL/devices/ventus/`）
OpenCL 设备驱动核心，把 OpenCL API 翻译成 `vt_*` driver 调用。
- `pocl_ventus.cc:71-98` — 设备初始化，链接 LLVM、libclc
- `pocl_ventus.h:28-60` — `vent_device_data` 结构，含 kernel 队列
- `loadelf.cpp` — 加载 LLVM 编译出的 Ventus ELF，解析段、重定位
- `rtlsim_backend_loader.hpp` — dlopen `libVentusRTL.so`，按 `VENTUS_BACKEND` 选择后端

**对应硬件**：POCL `clEnqueueNDRangeKernel` → 拆 CTA → driver `vt_run(wg_metadata)` → 最终硬件 `host_req.valid`（§2.6）。

#### Spike ISA simulator（`spike/riscv/`）
**功能级** RISC-V 仿真器，扩展了 Ventus 自定义指令。
- `encoding.h` — 自动从 riscv-opcodes 生成
- `ventus_custom.cc/.h` — Ventus 自定义指令的 execute 实现
- `ventus_custom_arith.h` — 算术语义
- `ventus_mma.h` — MMA 指令语义
- `ventus_shuffle.h` — lane 间 shuffle
- `gvmref/` — **GVM 参考模型实现**（也可独立用，与 RTL 仿真做 cross-check）

**对应硬件**：spike 是 **指令级 functional model**，不模拟流水线、缓存、时序。一条 `vadd.vv` 在 spike 里是 32 路并行的纯计算，在硬件里是 SIMT 流水 + L1D miss + scoreboard。**spike 的 cycle 数毫无意义，只有"结果对不对"有意义。**

#### Host driver（`driver/`）
统一 `vt_*` API，按 `VENTUS_BACKEND` 切后端。
- `include/ventus.h:86-100` — `vt_dev_open` / `vt_dev_caps` / `vt_upload_kernel_buffer` / `vt_run`
- `driver/auto_select/ventus.cpp` — 按 env var 选后端
- `driver/spike_device/ventus.cpp` — 调 spike 共享库
- `driver/rtlsim_device/ventus.cpp` — dlopen `libVentusRTL.so`
- `driver/cyclesim_device/ventus.cpp` — dlopen `libVentusCycleSim.so`
- `driver/gvm_device/ventus.cpp` — dlopen `libgvmref.so`
- `driver/ptx_device/ventus.cpp` — dlopen sbtsim 翻译器（需 CUDA）

**对应硬件**：driver 是 host 程序与"虚拟设备"之间的边界。kernel arg buffer = `host_req.bits.wg_metadata`；MMIO 写 = `vt_write_register`。

#### gpgpu/sim-verilator（`gpgpu/sim-verilator/`）
**Chisel RTL → Verilator 5.050** 仿真包装。
- `ventus_rtlsim.cpp/h:21-45` — kernel metadata 结构（含维数、arg buffer 指针）
- `ventus_rtlsim_impl.cpp` — Verilator DPI 接口（C++ ↔ Verilated `Vdut`）
- `kernel.cpp` — 单 kernel 执行管理（push wg、wait done）
- `gvm.cpp` — 调 GVM 参考模型 cross-check
- `gvm_dpic.cpp` — DPI-C 通信（每周期可触发 GVM 比对）
- `physical_mem.cpp` — 模拟 DDR 物理内存（参考 §2.4）

**关键构建参数**（`gpgpu/sim-verilator/verilate.mk`）：
- `VLIB_NPROC_DUT` — Verilator `--threads` 数（默认 8，机器核少要调小）
- `--trace-fst` — 开 FST 波形
- `--assert` — 启用 Chisel assert
- `-j 192` — Verilator 编译并行度

**对应硬件**：这就是真硬件本身（Chisel 出的 RTL）。每个 Verilator 周期 = 一个时钟上升沿。**唯一有时序意义的的后端。**

#### cyclesim（`cyclesim/src/`）
C++/SystemC 周期精度仿真器，比 RTL 快、比 spike 准。
- `main.cpp` — SystemC `sc_main` 入口
- `CTA_Scheduler.cpp/.hpp` — CTA 分发模型
- `sm/` — SM 内主要单元（不展开 RTL，按行为模型）
- `ramulator.cpp/.hpp` — 接 Ramulator DRAM 模型（DDR 时序）
- `gvm.cpp` — GVM 集成

**对应硬件**：cycle-accurate 但**不是 RTL**。`VENTUS_TIMING_DDR=0` 可关 DDR 延迟，跑得更快但更不准。

#### sbtsim（`sbtsim/`）
SBT (Sandboxed Binary Translator) **PTX → Ventus ISA** 翻译器，让 CUDA 程序跑在 Ventus 上。需要宿主 NVIDIA driver（`build-ventus.sh:83-101` 自动检测），无 NVIDIA driver 时跳过。

#### GVM 比对（横切多个后端）
- RTL/GVM 仿真：每条 Ventus 指令派发时同时调 `libgvmref.so`（spike 的 reference impl），比较 GPR/VGPR、PC、active mask
- 若 RTL 与 GVM 不一致 → 仿真器 abort，输出不一致点
- 编译产物：`libVentusGVM.so`、`libVentusGVM-{withcache,nocache}.so`（with-cache 模式更慢但更全）

### 3.3 后端选择矩阵

| `VENTUS_BACKEND` | 值 | 速度 | 时序精度 | 用途 |
|------------------|----|----|---------|------|
| `spike` / `isa` | spike ISA sim | **最快**（指令级） | 无 | 软件功能验证、CTS |
| `rtlsim` / `rtl` / `gpgpu` | Verilator | **最慢**（cycle-true） | RTL 精度 | 硬件验证、bug 复现 |
| `cyclesim` / `systemc` / `simulator` | C++/SystemC | 中等 | 行为级时序 | 大规模仿真的折中 |
| `gvm` | GVM 参考模型 | 快 | 无 | 给 RTL/GVM 做"金标准" |
| `ptx` | sbtsim | 中等 | 无 | CUDA 程序直接跑 |

---

## 4. 软件行为 ⇄ 硬件实现 完整映射表

下表把软件层"看得见"的每一个概念，对应到硬件层"实际怎么做"：

| 软件层 | OpenCL / API | LLVM / libclc | driver (`vt_*`) | 硬件实现 |
|--------|--------------|---------------|-----------------|----------|
| Workgroup (CTA) | `clEnqueueNDRangeKernel(local=N)` | kernel metadata 编码 | `vt_run(wg)` | CTA scheduler → 某 SM |
| Work-item | `get_global_id(0)` | `_get_global_id → CSR read` | （透传） | lane i，CSR 0x800 |
| Warp | （隐含，每 32 thread） | （隐含） | （透传） | warp scheduler slot |
| Barrier | `barrier(...)` | `BARRIER` 指令 | （透传） | SIMT stack push + 同步计数 |
| Local memory | `__local` | `LDS_BASE + offset` 寻址 | `vt_alloc_lds` | LDS SRAM 128 KB |
| Private mem | （自动 spill） | `VentusPromoteAlloca` → VGPR | — | VGPR 寄存器（或 spill 到栈） |
| Global mem | `__global` pointer | RV32 load/store | `vt_copy_to/from_dev` | L1D → L2 → DDR |
| Kernel arg | `clSetKernelArg` | ABI: SGPR | `vt_upload_kernel_buffer` | host_req.bits.wg_metadata.SGPR |
| Divergent branch | `if (get_global_id(0) > 0)` | divergent 检测 → mask | （透传） | SIMT stack + lane mask |
| MMA (TensorCore) | `__mma` 内建 | `VentusMMAUtils.cpp` → MMA 指令 | — | tensorcore 单元 |
| Workgroup ID | `get_group_id(0)` | CSR 0x808/0x809/0x80a | （硬件写入 CSR） | host_req 派发时填入 |
| 程序结束 | kernel return | `ENDPRG` 指令 | wait_for_completion | warp retirement → host_rsp |

---

## 5. 测试与回归

### 5.1 测试集

| 集合 | 位置 | 内容 |
|------|------|------|
| GPU-rodinia | `rodinia/opencl/` | 21 个经典 GPGPU benchmark（bfs、gaussian、hotspot、kmeans、nn、streamcluster、lud、heartwall、srad、cfd、dwt2d、backprop、b+tree、pathfinder、nw、particlefilter、lavaMD、hybridsort、myocyte、leukocyte、bfs） |
| Ventus testcases | `testcases/` | 自编用例，含 `TensorCoreCase/`、`_get_case/`、`others/`、`mnist`、`mnist_conv_small`、`matadd`、`vecadd`、`lds_corruption` |
| OpenCL-CTS | `OpenCL-CTS/` | Khronos 官方一致性测试套件（需要 `--build cts`，仿真极慢，仅 spike 跑） |

### 5.2 `regression-test.py`

- 入口（`regression-test.py`）：薄包装，真正实现 `tools/regression-test/`
- 默认 checklist = 全部 23 个核心用例（在 spike 上 1 分钟跑完）
- 关键参数：
  - `-t TIMEOUT_SCALE`：相对超时倍率
  - `-j JOBS`：并行进程数
  - `--checklist`：`all|cycle|isa|rtl-no-cache|rtl-with-cache|sbt` 或逗号分隔索引
  - `--matrix`：一次跑多个 (backend, checklist) 组合
  - `--repeat N`：每个用例重复 N 次（RTL with-cache 默认 10 次以捕获偶发 bug）
  - `--numactl auto|off|require`：把 RTL worker 绑 NUMA node（rtl 后端每 worker 自带 8 线程）

### 5.3 实测结果（spike 后端，2026-07-06 容器内）

| 项 | 结果 |
|----|------|
| 构建 | LLVM + spike + ocl-icd + libclc + gpgpu-rtlsim + cyclesim + driver + pocl + rodinia 全栈成功 |
| `install/` | 2.3 GB |
| 冒烟 `gaussian` (spike) | PASS — `"CPU & OpenCL results match, OK!"`，Exec 129.5 s |
| 全量回归 `-t 4 -j 16` | **23 passed / 0 failed / 0 flaky** |

通过用例：`matadd`、`vecadd_4096`、`gaussian_16`、`b+tree_128`、`backprop_1024`、`bfs_4096`、`nn_1024`、`nn_64k`、`kmeans_512`、`pathfinder_32x64_h4`、`hotspot_64_4_4`、`hotspot3D_64x8_i1`、`hotspot3D_512x2_i1`、`nw_80`、`heartwall_1`、`srad_1_1_64`、`lud_64`、`streamcluster_256`、`mnist_conv_small`、`mnist`、`lds_corruption`、`cfd_i1`、`dwt2d_192`

---

## 6. 仿真精度对比与选型

| 你想知道什么 | 用哪个后端 |
|------------|-----------|
| "OpenCL 程序结果对不对" | **spike**（最快） |
| "硬件 RTL 是否实现了某指令" | **rtlsim**（唯一 RTL 精度） |
| "这套 kernel 在真实芯片上跑得多快" | **cyclesim**（行为级时序模型） |
| "RTL 跟金标准是否一致" | **gvm**（自动 cross-check，含 in RTL sim） |
| "CUDA 程序能否在 Ventus 跑" | **ptx**（sbtsim 翻译） |

### 6.1 重要注意点
1. **spike 的 cycle 数无意义** —— 它不是 cycle-accurate。spike 1 ms ≠ 硬件 1 ms。
2. **rtlsim 需要 Chisel 重编** —— 修改 RTL 后必须 `bash build-ventus.sh --build gpgpu`，比软件编译慢得多。
3. **rtlsim 默认开 GVM 比对** —— 任何 GVM-RTL 不一致都会 abort；想关掉用 `--build "gpgpu"` 中的 nocache 变体。
4. **waveform 导出** —— `VENTUS_WAVEFORM=1` 让 rtlsim 导 FST、cyclesim 导 VCD；`VENTUS_WAVEFORM_BEGIN/END` 限制 rtlsim 波形段。
5. **DDR 时序** —— `VENTUS_TIMING_DDR=0` 关 cyclesim 的 DDR 延迟（默认开），rtlsim 当前不仿 DDR 时序。
6. **CTS 仅在 spike** —— OpenCL-CTS 规模太大，rtlsim/cyclesim 不现实。

---

## 7. 容器内的关键路径速查

```
/workspace/Babel/ventus-env/
├── build-ventus.sh                # 编排脚本
├── env.sh                          # 必须 source
├── install/                        # 全部产物
│   ├── bin/                        # spike, poclcc, clang-16, llvm-* (115 个)
│   ├── lib/
│   │   ├── libpocl.so              # POCL 设备驱动（OpenCL 实际入口）
│   │   ├── libauto_select_driver.so
│   │   ├── libspike_driver.so
│   │   ├── librtlsim_driver.so
│   │   ├── libcyclesim_driver.so
│   │   ├── libgvm_driver.so
│   │   ├── libVentusRTL.so         # Chisel→Verilator 仿真模型
│   │   ├── libVentusRTL-{nocache,withcache}.so
│   │   ├── libVentusCycleSim.so
│   │   ├── libVentusGVM.so         # RTL 内嵌 GVM 比对器
│   │   ├── libVentusGVM-{nocache,withcache}.so
│   │   └── libgvmref.so            # spike 提供的金标准
│   └── include/CL/                 # OpenCL headers
├── llvm/llvm/lib/Target/RISCV/    # Ventus LLVM 后端
├── spike/riscv/                    # Ventus 扩展的 spike
├── driver/                         # host driver + 各后端粘合
├── pocl/lib/CL/devices/ventus/    # POCL ventus 设备
├── gpgpu/sim-verilator/           # Verilator 顶层（Vdut）
├── cyclesim/src/                   # SystemC 周期仿真
├── sbtsim/                         # PTX → Ventus 翻译
├── rodinia/opencl/                 # 21 个 rodinia benchmark
├── testcases/                      # Ventus 自编用例
├── OpenCL-CTS/                     # Khronos CTS
├── regression-test.py              # 入口（包装 tools/regression-test/）
└── build-logs/                     # 构建日志
    └── build-ventus.full.log
```

宿主机对应路径：把 `/workspace/Babel` 换成 `/home/s8/Babel` 即可（bind mount 同一份文件）。

---

## 8. 排错速查

| 现象 | 根因 | 修复 |
|------|------|------|
| `clBuildProgram` 失败 | LLVM 版本不对 / libclc 没装 | `which clang` 应为 `install/bin/clang` |
| POCL 找不到 device | `OCL_ICD_VENDORS` 没指向 libpocl.so | `source ventus-env/env.sh` |
| `vt_dev_open` 失败 | backend .so 加载失败 | `ldd install/lib/lib<backend>_driver.so` |
| Verilator `--threads 11` 报错 | `VLIB_NPROC_DUT` > CPU 核数 | 改 `gpgpu/sim-verilator/verilate.mk` |
| Spike 跑完终端无回显 | terminal mode 残留 | 输 `stty echo` |
| RTL `Inconsistent terms` | verilator 偶发 bug | 重跑一次 |
| `CMakeCache.txt` 路径冲突 | 跨容器/宿主混用 build dir | mv 该 build dir 到 `temp/deleted/` |
| SELinux `Permission denied` | bind mount 缺 `:z` | 见 `docker-ventus-setup.md` §7.6 |

---

## 9. 参考文档

- 容器实例化：`doc/eda/docker-ventus-setup.md`
- Ventus 硬件白皮书：`ventus-gpgpu-doc/承影GPGPU架构文档手册v2.01.pdf`
- Ventus ISA 手册：`ventus-gpgpu-doc/Ventus_Instruction_Set_Architecture_specification_v20250321.pdf`
- Babel 端 ISA 摘要：`doc/isa/{overview,instructions,examples}.md`
- Babel 端算子文档：`doc/operators/{matmul,attention,softmax,rmsnorm,...}.md`
- 上游 Ventus GitHub：`https://github.com/THU-DSP-LAB/ventus-gpgpu`
