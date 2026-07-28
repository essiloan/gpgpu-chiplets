---
name: bb-invoke-xcelium
description: "调用 Cadence Xcelium 26.03-a081（xrun）做 RTL 功能仿真与门级 SDF 仿真，开 +rwc 访问 + 全覆盖率编译（cov_work/）+ UVM，产出 sim log / VCD / cov_work 目录。覆盖率 *收集* 交由 bb-collect-coverage 接续。触发场景：(1) bba-guru-verification 完成 TB 后跑回归；(2) RTL 修复后回归验证；(3) 门级 SDF 回归；(4) 显式 /bb-invoke-xcelium。"
user-invocable: true
---

# bb-invoke-xcelium

## 职责
Cadence 数字仿真 leaf 工具。把 `file_list.f`（RTL）或门级网表 + SDF 连同 testbench 喂给 `xrun`，开 `-access +rwc`（信号可读/写、波形可见）、`-coverage all`（`cov_work/` 编译）与 UVM 库，产出 sim log、VCD 波形与 `cov_work/` 覆盖率目录。当前 `Chiplet_Server` 未发现 `imc`，所以可选快照报告只在 `imc` 存在时执行，缺失时输出 `BB_IMC_SNAPSHOT_SKIPPED`。

调用方：`bba-guru-verification`。下游消费者：`bb-collect-coverage`（读 `cov_work/` 跑 `imc`）。**禁止使用**：Task / Agent / Skill。

> 这是 cadence_harness 的开源 `bb-invoke-verilator` 等价物。覆盖率 **编译** 在此（`-coverage all`），覆盖率 **收集/报告** 在 `bb-collect-coverage`（`imc -exec`）；两者解耦 —— 本 skill 只保证 `cov_work/` 被正确产出。

## Input Args

| arg | type | required | default | notes |
|-----|------|----------|---------|-------|
| file_list | path | RTL 模式 yes | — | `file_list.f`（bb-find-module-deps 产出，一行一个 RTL 路径）|
| tb_top | path | yes | — | `designs/<name>/tb/tb_top.sv` |
| top_module | string | no | `tb_top` | 顶层 testbench 模块名（`-top`）|
| design_name | string | yes | — | 路径 key `designs/<name>/sim_results/` |
| mode | enum | no | `rtl` | `rtl`（功能仿真）\| `gate`（门级 SDF 仿真）|
| netlist | path | gate 模式 yes | — | 门级网表（Genus `netlist.v`）|
| sdf_path | path | gate 模式 yes | — | 门级 SDF（Genus `<top>.sdf`）|
| sdf_instance | string | no | `/tb_top/dut` | SDF 反标实例路径（`-sdf max:<inst>=<sdf>`）|
| seed | int | no | `1` | `+rand_seed=<seed>` |
| enable_vcd | bool | no | true | advisory — VCD 由 TB 的 `$dumpfile`/`$dumpvars` 产生（xrun 无 `-defined_vcd_file`）|
| enable_coverage | bool | no | true | **ASAP7 强制 true**，否则 `cov_work/` 为空 |
| cov_work | path | no | `<out_dir>/cov_work` | 覆盖率目录（`-covworkdir`）|
| imc_report_tcl | path | no | — | 非空则脚本末尾 `imc -exec <tcl>`（快照报告；正式收集仍走 bb-collect-coverage）|
| stamp | string | no | auto `YYYYMMDD-HHMMSS` | 产物时间戳 |

## Output Contract

写入 `designs/<name>/sim_results/`：

| 字段 | 说明 |
|------|------|
| `vcd_path` | `designs/<name>/sim_results/<stamp>.vcd`（enable_vcd=true 时）|
| `cov_dir` | `designs/<name>/sim_results/cov_work/`（bb-collect-coverage 的唯一消费路径）|
| `log_path` | `designs/<name>/sim_results/xrun_<stamp>.log` |
| `script_path` | `run_xcelium_<stamp>.sh` |
| `sim_time_ns` | `$finish at <ns>` 解析出的仿真时刻 |
| `assertions_pass` | bool — 无 `xmvlog: *E`/`xmsim: *E` 错误且无 `Assertion failed` |
| `valid` | bool — exit 0 且 assertions_pass |
| `error` | `null` 或 `VERSION_MISMATCH` / `XCELIUM_TIMEOUT` / `LICENSE` / 具体消息 |

## 3-Phase 执行

**Phase 1 — render**：`$BB_CAD_PYTHON …/render_xcelium_sh.py` 生成 `run_xcelium_<stamp>.sh`。RTL 模式渲染 `xrun -f file_list.f <tb_top> -top <tb_top> -sv -uvm -access +rwc -timescale 1ns/1ps -coverage all -covworkdir cov_work`；gate 模式渲染 `xrun -v netlist.v -sdf max:<sdf_instance>=<sdf>`（实例反标；VCD 由 TB 的 `$dumpfile`/`$dumpvars` 产生）。可选末尾追加带 `command -v imc` guard 的 snapshot block；当前服务器缺失 IMC 时只输出 skip marker。纯字符串拼接，不调用工具。

**Phase 2 — run**：`$BB_CAD_PYTHON …/run_xcelium.py`
1. `source $BB_CAD_ENV`（默认 `.claude/scripts/cadence_env.sh`）
2. 版本校验：`xrun -version` 含 `26.03`，否则 `error=VERSION_MISMATCH`
3. license：捕获 license checkout 失败 → `LICENSE`
4. `timeout $BB_CAD_TIMEOUT_BB_INVOKE_XCELIUM bash <script> > <log> 2>&1`
5. 日志尾追加 `exit:<rc>`

**Phase 3 — parse**：`$BB_CAD_PYTHON …/parse_sim_log.py` 正则提取 `$finish at <ns>`、`xmvlog: *E`/`xmsim: *E`、`Assertion failed`、`TEST PASS`/`TEST FAIL` → `sim_summary_<stamp>.json`。

## 收敛 / 失败（供 bba-guru-verification 决策）

| 结果 | 动作 |
|------|------|
| `valid=true`, `assertions_pass=true` | 调 `bb-collect-coverage`（读 `cov_work/`）|
| `valid=true`, `assertions_pass=false` | `rtl-needs-fix`（带 assertion 行号 / stack）|
| `error=LICENSE` | `escalate-user`（license 不可自动修复）|
| `error=XCELIUM_TIMEOUT` | 拆短回归 / 减 seed 数 / 加超时 |
| `error=VERSION_MISMATCH` | 修 `cadence_env.sh`（见 Gotcha #1）|
| `xmvlog: *E,xxx` 编译错 | RTL 问题 → `rtl-needs-fix`（带 xrun log 行号）|
| gate 模式 SDF annotate 失败 | 检查 `sdf_instance` 路径 / 用 `-sdf_cmd_file`（见 Gotcha #3）|

## 资源索引
- scripts：`render_xcelium_sh.py` / `run_xcelium.py` / `parse_sim_log.py`
- references：`xcelium_flags.md`（xrun 常用 flag 速查）
- Gotcha：`xcelium_pitfalls.md`（+rwc 波形可见、-coverage all、SDF 反标顺序、UVM `$UVM_HOME`、license）
