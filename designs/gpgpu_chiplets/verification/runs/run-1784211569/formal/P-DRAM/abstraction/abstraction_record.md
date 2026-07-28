# DRAM Storage-Data Abstraction Record — RTL-C-0009 (run-1784211569)

Authorized this round: verification-owned, control-preserving abstraction of ONLY the M15
storage data content, to close P_DRAM_INIT_PROGRESS and P_READY_STABLE which did not
converge on the unmodified full-storage model. Product RTL, PRD/ARCH/MAS, manifests and
`.claude/**` untouched (read-only). All artifacts here are under `verification/`.

## Cutpoints (exhaustive)
| # | Signal | Concrete source | Abstract source | Rationale |
|---|--------|-----------------|-----------------|-----------|
| 1 | `ret_data_q` (VALID-hit read) | `store_q[ridx].data` | free input `abs_rdata_free` | pure datapath; in COI of NEITHER property |
| 2 | `ret_check_q` (VALID-hit read) | `store_q[ridx].check` | free input `abs_rcheck_free` | reaches control only via M14 `ecc_ue_q→ue_count_global_q`; freeing = over-approx |

Removed state: `store_q[*].data[1023:0]`, `store_q[*].check[71:0]` (256×1096 ≈ 280,576 flops).
The uninitialized-read path keeps its exact hard-coded zero return (`{1024{1'b0}}`,
`{72{1'b0}}`) — unchanged.

## Retained bit-identical (NOT abstracted)
M14/M15 init & refresh FSM and next-state; `init_ctr`; `refresh_timer/active/overdue/block`
(M15) and `refresh_timer/needed/active/debt/block` (M14); reset/READY/DEGRADED/FAILED
transitions and FAILED stickiness; cmd/rsp handshake (`cmd_ready`, `tsv_cmd_*`,
`rvalid/rtag`, `status_valid/status`); backpressure (`refresh_block`, `lat_free_valid`,
latency pipe at full `LAT_PIPE_DEPTH=64`); thermal (`temp_warn/crit`); `fault_inject_count`;
sparse **address bookkeeping** (`valid/layer/group/row/col/fault_inject`) and the
`sparse_lookup` HIT/UNINIT decision incl. the `status_q<=STATUS_FAILED` uninitialized path.

## Assumptions used
NONE beyond the sealed RTL interface. `abs_rdata_free`/`abs_rcheck_free` are UNCONSTRAINED
free inputs. There is no assume of READY, no assume of progress, no threshold change, no RTL
parameter change in the main proof, and no assumption from which a property consequent is
derivable. (This satisfies authorized-scope items 4 and the negative-mutation requirement 7.)

## Soundness
1. **Over-approximation.** Replacing the read payload with unconstrained free inputs can only
   enlarge the reachable set of `ecc_ue_q` (M14) and hence `ue_count_global_q`. Any property
   proven under a superset of behaviors holds on the concrete design. ∎ (necessary direction
   for the two ASSERTs).
2. **Control-projection equivalence** (miter `../miter/dram_control_projection_miter.sv`).
   On a reduced precise instance (`SPARSE_DEPTH=4`, `LAT_PIPE_DEPTH` unreduced) the abstract
   and precise M15 fed identical legal inputs produce bit-identical `cmd_ready, rvalid, rtag,
   status_valid, status, temp_warn, temp_crit` and identical internal
   `bb_state_q, refresh_overdue_count_q, ret_uninit_q, refresh_active_q, refresh_block_q,
   init_ctr_q` for ALL free read-data values. rdata/rcheck (the datapath) are deliberately
   excluded from equivalence.
3. **Depth generalization (stated honestly).** The miter is proven at `SPARSE_DEPTH=4`. The
   control logic is parametrically identical for all depths and, per the COI report, storage
   data content has no structural path to control except the freed cutpoint (item 2). Storage
   *address bookkeeping* does not change the control projection either (it only selects
   hit/uninit, which the miter proves equivalent). Therefore control-projection equivalence
   is depth-independent and the RD=4 proof establishes it for the default 256. This is a
   data-independence argument, not a hidden assumption; the miter is the machine-checked core.

## Non-vacuity / mutation obligations (see ../ run + report)
- Reachability covers on the abstract top: READY (M14/M15), FAILED, overdue>0-in-READY,
  temp-crit escalation, plus both must-prove ANTECEDENT covers (guard satisfiable).
- Negative mutations that MUST be caught:
  * M-A: remove the BS_READY/BS_DEGRADED refresh-freeze guard ⇒ P_DRAM_INIT_PROGRESS FALSIFIED.
  * M-B: break the READY-stable condition (drop a FAILED-transition guard) ⇒ P_READY_STABLE FALSIFIED.
  * M-C: delete the `store_q[ridx].valid` uninit guard ⇒ miter M_EQ_UNINIT/M_EQ_STATUS CEX
    (guards against a vacuous equivalence pass).

## Evidence grade of any resulting PASS
`formal-proven-on-validated-control-equivalent-storage-abstraction` — NOT a claim that the
full-capacity behavioral storage array itself was proven without abstraction.
