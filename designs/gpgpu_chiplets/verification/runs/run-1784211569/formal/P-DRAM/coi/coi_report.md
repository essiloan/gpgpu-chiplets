# P-DRAM Cone-of-Influence Report — RTL-C-0009 (run-1784211569, iteration 3)

Purpose: establish, from the sealed RTL text, the boundary between the **control state**
that the two must-prove DRAM properties depend on and the **storage-data content state**
that they do not — so that a conservative, control-preserving abstraction of the storage
data content is provably sound (over-approximation) for these two properties.

Sources (byte-identical to sealed RTL-C-0009; normalized copies differ only by
`default_nettype none -> wire`, see `../normalized/normalize.diff`):
- M14 `dram_stack_controller.sv` (894 lines)
- M15 `dram_stack_blackbox.sv`   (519 lines)
- Harness/properties `../wp_dram_fpv_top.sv`

Independent corroboration of the state-explosion problem (not an assumption):
- Main proof (unmodified full storage): 01:07:40 wall, 583.2 GB peak tree RSS, host had
  691 GiB free at peak — no verdict. (`../job_result.json`, session log sha256
  882457be910b2146d374f9cbedb984df27ea49babeff6f83d65186c6a08acd93)
- Mutation attempt: JasperGold **killed during elaboration** with WNL080/WNL081/ENL108
  (UNIX signal 9), "dram_stack_controller has the biggest registered footprint",
  peak RSS 23.3 GB — i.e. the full storage array is intractable even before proof.
  (`../mutation/mutation_job_result.json`, jg console log)

---

## 1. The two must-prove properties (from wp_dram_fpv_top.sv)

### P_DRAM_INIT_PROGRESS  (lines 207-211)
```
((u_m15.bb_state_q == BS_INIT) || (u_m15.bb_state_q == BS_RESET)) |->
    (u_m15.refresh_overdue_count_q == 6'h0)
```
Referenced state: `u_m15.bb_state_q`, `u_m15.refresh_overdue_count_q`. Both in M15.

### P_READY_STABLE  (lines 217-224)
```
(u_m14.ctrl_state_q == ST_READY && !temp_crit_m15 &&
 u_m14.ue_count_global_q < UE_CASCADE_THRESH &&
 u_m14.refresh_debt_count_q < REFRESH_DEBT_THRESH) |=>
    (u_m14.ctrl_state_q != ST_FAILED)
```
Referenced state: `u_m14.ctrl_state_q`, `temp_crit_m15` (= `u_m15.temp_crit_q`),
`u_m14.ue_count_global_q`, `u_m14.refresh_debt_count_q`.

---

## 2. Backward COI of each referenced signal (structural, from RTL)

### 2.1 `u_m15.bb_state_q`  (M15 FSM)
Next-state `bb_state_d` (always_comb `bb_fsm`, lines 224-244) is a function ONLY of:
`bb_state_q`, `temp_crit_q`, `temp_warn_q`, `refresh_overdue_count_q`, `init_ctr_q`.
- `init_ctr_q` (lines 288-292): counts only in BS_INIT; depends on `bb_state_q` only.
- `temp_crit_q`, `temp_warn_q` (lines 487-492): driven by `thermal_inject_ctr_q`
  countdown; NO storage dependency.
- `refresh_overdue_count_q`: see 2.2.
→ **No path to `store_q.data` / `store_q.check`.**

### 2.2 `u_m15.refresh_overdue_count_q`  (M15 mandatory counter)
Driven at lines 315-337 and 416-418. Inputs:
`bb_state_q`, `bb_state_d`, `refresh_active_q`, `refresh_timer_q[]`, `cmd_valid`,
`cmd_ready`, `cmd_op` (the OP_REFRESH decrement path).
- `refresh_active_q`, `refresh_timer_q[]` (lines 322-329): pure FSM-gated timers; no store.
- `cmd_ready` (line 501): `(BS_READY||BS_DEGRADED) && lat_free_valid && (refresh_block_q==0 || cmd_op==OP_REFRESH)`.
  `lat_free_valid` (lines 189-198) depends only on `lat_valid_q[]`; `refresh_block_q`
  is a self-decrementing timer. No store.
- `cmd_valid`, `cmd_op` are free primary inputs at the FPV top.
→ **No path to `store_q.data` / `store_q.check`.**

### 2.3 `u_m14.ctrl_state_q`  (M14 FSM)
Next-state `ctrl_state_d` (always_comb `ctrl_fsm`, lines 797-840) is a function ONLY of:
`ctrl_state_q`, `temp_crit`, `temp_warn`, `ue_count_global_q`, `init_ctr_q`,
`refresh_debt_count_q`.
- `temp_crit`/`temp_warn` are M15 thermal outputs (2.1 — no store).
- `init_ctr_q` (M14 lines 448-454): FSM-gated counter.
- `ue_count_global_q`: see 2.4.
- `refresh_debt_count_q`: see 2.5.
→ Only storage reachability is via `ue_count_global_q` (2.4). Analyzed below.

### 2.4 `u_m14.ue_count_global_q`  (M14 mandatory counter)
Driven at lines 565-569: `if (ecc_ue_q && tsv_rvalid) ue_count_global_q++`.
- `ecc_ue_q` (always_comb `ecc_check`, lines 309-327) is a function of `tsv_rcheck`.
- `tsv_rcheck` <= M15 `rcheck` <= `ret_check_q` <= `store_q[ridx].check` (M15 lines 455-457).
→ **This IS a structural path into storage `.check`.** `ue_count_global_q` therefore
  lies in the COI of P_READY_STABLE. This is the ONE storage→control back-edge, and it
  is the reason a naive blackbox is unsound. The abstraction (Section 3) handles it by
  a **conservative cutpoint**: `ret_check_q` (hence `ecc_ue_q`) becomes a free symbol, so
  `ue_count_global_q` can take ANY reachable value including the worst case — an
  over-approximation, never a restriction.

### 2.5 `u_m14.refresh_debt_count_q`  (M14 mandatory counter)
Driven at lines 522-559. Inputs: `ctrl_state_q`, `ctrl_state_d`, `refresh_timer_q[]`,
`refresh_needed_q`, `tsv_cmd_valid_q`, `tsv_cmd_ready`, `tsv_cmd_op_q`.
- `tsv_cmd_ready` = M15 `cmd_ready` (2.2 — no store).
- All others are M14 FSM-gated timers/registers.
→ **No path to `store_q.data` / `store_q.check`.**

### 2.6 `temp_crit_m15`  — see 2.1 (thermal, no store).

---

## 3. Storage-data-content state that is OUTSIDE both cones

M15 `store_q` is `sparse_entry_t [0:255]`, each entry =
`{valid, layer[1:0], group, row[9:0], col[9:0], data[1023:0], check[71:0], fault_inject}`.
Total storage-array state ≈ 256 × 1121 = **286,976 flops**, dominated by
`data` (256×1024 = 262,144) and `check` (256×72 = 18,432).

Fan-OUT of `store_q.data` and `store_q.check` (where the read path sends them):
- `ret_data_q` <= `store_q[ridx].data` (line 456) → output `rdata` → M14 `tsv_rdata`
  → `axi_rdata` (DATA only; never a control input to any FSM/counter).
- `ret_check_q` <= `store_q[ridx].check` (line 457) → output `rcheck` → M14 `tsv_rcheck`
  → `ecc_ue_q`/`ecc_ce_q` → `ue_count_global_q` (2.4), `first_fault_snapshot_q`, B/R resp.

Conclusion:
- `store_q.data` (262,144 flops) reaches ONLY datapath outputs (`rdata`/`axi_rdata`).
  It is in the COI of NEITHER must-prove property. Safe to cut.
- `store_q.check` (18,432 flops) reaches control ONLY through `ecc_ue_q → ue_count_global_q`,
  which is in the COI of P_READY_STABLE. Cutting it to a free symbol is a sound
  over-approximation (frees `ue_count_global_q` to any reachable value).
- The `store_q` address-bookkeeping fields (`valid/layer/group/row/col/fault_inject`,
  256×15 = 3,840 flops) drive `sparse_lookup` (hit/miss/uninit) and the
  `status_q<=STATUS_FAILED` uninit path. These are RETAINED exactly (not abstracted) so
  that `cmd_ready`, `status`, and the uninitialized-read behavior remain bit-identical.

---

## 4. Abstraction decision (authorized scope)

Cut ONLY the storage **data content** (`data[1023:0]`, `check[71:0]`) of M15 `store_q`,
replacing the read-return payload with a free symbolic value. Retain, bit-identical:
M14/M15 init & refresh FSMs; `refresh_timer/needed/active/debt/overdue/block`; reset,
READY, DEGRADED, FAILED transitions and stickiness; cmd/rsp handshake (`cmd_ready`,
`tsv_cmd_*`, `rvalid/rtag`, `status_valid/status`); backpressure (`refresh_block`,
`lat_free_valid`); thermal (`temp_warn/crit`); every counter/threshold in a property
guard or consequent; and the sparse address-bookkeeping that decides hit/uninit.

This is a conservative over-approximation: freeing read data/check can only ADD behaviors
(more possible `ecc_ue_q`, hence more possible `ue_count_global_q` trajectories), so any
property proven on the abstract model holds on the concrete model. Section 3 of the
miter (see `../miter/`) discharges the control-projection equivalence obligation on a
reduced-depth precise instance.

Prohibited and NOT done: no blackbox of whole M14/M15; no INIT/refresh threshold change;
no RTL parameter edit in the main proof; no direct assume of READY/progress; no assumption
from which a property consequent is derivable.
