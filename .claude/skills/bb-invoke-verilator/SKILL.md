---
name: bb-invoke-verilator
description: "用开源 Verilator 5.050（OSS，license-free）+ C++ testbench 做功能仿真与 line/branch/toggle 覆盖率 —— xcelium+IMC 的 IMC-free 备选引擎。产出 sim log + coverage.dat → test_report.json（line/branch/toggle 为真实测量值，非 functional-only 兜底）。触发场景：(1) IMC 未装时做真覆盖率 sign-off；(2) CI/无 license 回归；(3) 显式 /bb-invoke-verilator。"
user-invocable: true
---

# bb-invoke-verilator

## 职责

OSS Verilator 数字仿真 leaf 工具。把 RTL `file_list.f` + **C++ testbench** 喂给 `verilator --cc --exe --build --coverage`，编译成 C++ 仿真器并运行，产出 sim log、`coverage.dat`，再由 `verilator_coverage` 生成 line/branch/toggle/expr/fsm 百分比。**全程无需 IMC、无需 Xcelium license、无需 UCIS 解析器**——line/branch/toggle 是真实测量值（区别于 IMC 缺失时的 functional-only 兜底）。

调用方：`bba-guru-verification`（作为 `--engine verilator|xcelium` 的备选）。下游消费者：覆盖率直接进 `test_report.json`（与 bb-collect-coverage 同 schema）。**禁止使用**：Task / Agent / Skill。

> 这是 cadence_harness 在 **IMC 未装/不可用** 时的真覆盖率路径。xcelium+IMC 仍是首选（functional + 完整 code coverage），本 skill 是 license-free 备选。详见 `doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md`。

## C++ testbench 契约（关键）

Verilator 用 **C++ testbench**（非 SV/UVM）。TB 必须（参考 `assets/tb_template.cpp`）：
1. `#include "V<top>.h"` + `verilated.h` + `verilated_cov.h`。
2. 驱动 clk + 激励（`dut->clk=0; dut->eval(); dut->clk=1; dut->eval();`）。
3. `printf("Coverage: NN %%\n")` 报功能覆盖率（被 `parse_verilator.py` 的 `SIM_COV_RE` 读取）。
4. `printf("TEST PASS\n")` / `"TEST FAIL\n"` 报回归结论。
5. `dut->final();` 后 **`VerilatedCov::write("coverage.dat");`** —— 不调用则无覆盖率产出。

> `bba-guru-verification` 选 verilator 引擎时需生成 C++ TB（对齐 DUT 接口），而非 SV/UVM TB。

## Input Args

| arg | type | required | 默认 | 说明 |
|-----|------|----------|------|------|
| file_list | path | yes | — | `file_list.f`（一行一个 RTL `.sv` 路径；`+` 行被忽略）|
| tb_cpp | path | yes | — | C++ testbench 路径（驱动 DUT）|
| top_module | string | yes | — | DUT 顶层模块名（仿真二进制为 `V<top>`）|
| design_name | string | yes | — | 路径 key |
| stamp | string | no | auto | 产物时间戳 |

## Output Contract

写到 `designs/<name>/sim_results/`（与 xcelium 同区）：

| 字段 | 说明 |
|------|------|
| `log_path` | `verilator_<stamp>.log`（含 build + sim + verilator_coverage 输出）|
| `script_path` | `run_verilator_<stamp>.sh` |
| `test_report` | `test_report.json`（**同 bb-collect-coverage schema**：`functional_coverage`、`code_coverage{line,branch,toggle}`、`tests`、`inputs`、`iteration_count`）|
| `sim_engine` | `verilator` |
| `code_coverage` | line/branch/toggle 真实测量值（来自 `verilator_coverage` summary）|
| `verilator_extras` | `{expr, fsm_state, fsm_arc}`（Verilator 额外指标，gate 不用，仅可见）|

## 3-Phase 执行

**Phase 1 — render**：`render_verilator_sh.py` 生成 `run_verilator_<stamp>.sh`：
```bash
verilator --cc --exe --build --top-module <top> --coverage -Mdir <obj_dir> <rtl.sv...> <tb.cpp>
<obj_dir>/V<top>                                   # 仿真（TB 写 coverage.dat）
verilator_coverage coverage.dat > cov_summary_<stamp>.rpt
```

**Phase 2 — run**：`run_verilator.py`：source env → `verilator --version` 含 `5.050` → `timeout $BB_CAD_TIMEOUT_BB_INVOKE_VERILATOR bash <script>` → 分类 `VERILATOR_TIMEOUT`/`VERILATOR_BUILD_FAILED`（OSS，无 LICENSE 类）。

**Phase 3 — parse**：`parse_verilator.py` 读 `cov_summary_<stamp>.rpt`（verilator_coverage summary：`line/toggle/branch/expr : NN.N%`）+ simlog 功能覆盖率 → `test_report.json`（fail-closed：缺指标 → valid=false）。

## 资源索引
- scripts：`render_verilator_sh.py` / `run_verilator.py` / `parse_verilator.py`
- assets：`tb_template.cpp`（C++ testbench 模板，含覆盖率写入约定）
