---
module: M03b
type: FSM
status: complete
parent: M03
module_type: interconnect
generated: 2026-07-07
---

# FSM — source_id_table_alloc (M03b)

Source: arch_doc.md §3.3, mas.md §2.3, mas.md §5.2 (SRC_ID_TABLE_DEPTH=32, C-04),
mas.md §5.5/§5.6 (FEAS-02 + CON-04 fix).

## 与 outstanding_tracker 的 invariant（CON-04 fix）

`SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH (=32)`，详见 `bridge_outstanding_tracker_fsm.md`。
M03b alloc 必须先于 M03f reserve；M03b release 必须晚于 M03f release。

## 状态列表（table allocator）

| 状态 | 描述 |
|------|------|
| IDLE              | 等待 GPU A channel 请求 |
| ALLOC_HASH (F2a)  | hash(source[15:8]) % 32 + slice 16-entry probe set（FEAS-02 fix 拆级）|
| ALLOC_MATCH (F2b) | linear probe final match（FEAS-02 fix 拆级）|
| FULL_BACKPRESSURE | 表满 OR outstanding_tracker 满；`tl_a_ready=0` 反压 GPU |
| RELEASE           | D channel 完成后释放表项（由 M03f release 触发，CON-04 fix 顺序）|

## 转移表

| 当前 | 条件 | 目标 | 副作用 |
|------|------|------|--------|
| IDLE | tl_a_valid=1 AND free_entry_exists AND M03f can_reserve | ALLOC_HASH | latch source[16]; compute hash |
| IDLE | tl_a_valid=1 AND (no_free_entry OR M03f full) | FULL_BACKPRESSURE | tl_a_ready=0 |
| ALLOC_HASH | always (1 cyc) | ALLOC_MATCH | slice 16-entry candidate set |
| ALLOC_MATCH | match found | IDLE | allocate entry; map source[16]→axi_id[8]; signal M03f reserve |
| ALLOC_MATCH | no match in sliced set (rare) | ALLOC_HASH | expand to full 32-entry probe (single retry) |
| FULL_BACKPRESSURE | entry_freed (M03f release 触发) | IDLE | tl_a_ready=1 |
| RELEASE | always (when D channel completed AND M03f has released) | IDLE | free entry |

## 分配算法（FEAS-02 fix：拆 F2a/F2b）

`SRC_ID_TABLE_DEPTH=32`，linear probe 全集为 32 entry，组合深度约 1.4 ns @ 1 GHz（超时序），
故拆为两级 pipeline：

- **F2a (ALLOC_HASH)**：以 `hash(source[15:8]) % 32` 为首次 probe 槽，向左右各扩展 8 entry 形成
  16-entry slice；该级仅做 slice 选择（16-entry MUX，~0.7 ns @ 1 GHz）。
- **F2b (ALLOC_MATCH)**：在 16-entry slice 内做 linear probe final match，输出 axi_id[8]
  与 occupied flag；~0.7 ns @ 1 GHz。
- 罕见情况：16-entry slice 内未命中（hash 碰撞严重），F2b 重入 F2a 做 full 32-entry scan；
  此路径多 cycle，不影响 throughput（统计上 < 0.1% 事务走此慢路径）。

> 备选方案（未选）：hash-based O(1) lookup——引入 hash 不可逆风险；或减 `SRC_ID_TABLE_DEPTH=16`——
> 损失 outstanding 容量。FEAS-02 fix 倾向保留 32-entry + 拆级，如综合阶段证明仍不够再换方案。

表项 record: `{source[16], axi_id[8], occupied, alloc_time_stamp[15:0]}`。
释放时机：D channel `valid && ready && (opcode is response)` AND M03f has released entry。

## 关键架构断言

- `assert_no_source_remap_loss`: 同一 source 在表中**只能**出现一次
- `assert_axi_id_unique`: 同一时刻**两个 outstanding** AXI ID 不重复
- `assert_backpressure_within_window`: free_count==0 OR M03f full implies tl_a_ready==0 within 1 cycle
- `assert_cap_invariant_hold` (CON-04 fix): 参见 `bridge_outstanding_tracker_fsm.md`
- `assert_alloc_reserve_order` (CON-04 fix): M03b alloc 必须先于 M03f reserve

## Mermaid 状态图

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> ALLOC_HASH: tl_a_valid & free & M03f_can_reserve
    IDLE --> FULL_BACKPRESSURE: tl_a_valid & (full OR M03f_full)
    ALLOC_HASH --> ALLOC_MATCH: always (1 cyc)
    ALLOC_MATCH --> IDLE: match_found
    ALLOC_MATCH --> ALLOC_HASH: no_match (rare, retry full scan)
    FULL_BACKPRESSURE --> IDLE: entry_freed (M03f release)
```
