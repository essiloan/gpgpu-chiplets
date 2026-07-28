# WCOMPLETION verification-owned normalization (RTL-C-0018, run-1784532406)
Source under test: designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv
sha256 fc0771599103cbfcb1fb1aa8bc2b67d627398ba3340f65cb698f45b53d1a213b (git 33b2f51)

Two behavior-preserving normalizations applied to the verification COPY only
(product RTL untouched, read-only):

1. `default_nettype none` -> `wire` (first directive). Identical to the reference
   P-DRAM normalize.diff; 0 functional change (all nets already declared logic).

2. Compact-FIFO shift-loop index reads `arr[i+1]` -> `arr[(i+1)%DEPTH]` for the
   W/B/R response FIFOs (W_FIFO_DEPTH=8, B_FIFO_DEPTH=8, R_FIFO_DEPTH=24).
   Rationale: each read sits in a `for (i=0;i<DEPTH;i++)` loop and executes ONLY
   under the guard `i < cnt-1 <= DEPTH-2`, so on every REACHED iteration i+1<DEPTH
   and `(i+1)%DEPTH == i+1` (identity). The modulo changes ONLY the statically-
   visible i==DEPTH-1 iteration, whose branch is never taken (dead), so no
   register ever receives a different value. This is a Verilator/slang-tolerated
   out-of-range READ that JasperGold's Verific frontend rejects statically
   (VERI-1216); the modulo makes the index provably in [0:DEPTH-1] with 0
   functional change. NOT an assumption, NOT a threshold/param/logic change.

## Round 2 abstractions (INIT fast-forward + WCL reduction) — for audit
Added under src_ff/ (product RTL & src/ round-1 copies untouched). Both are SOUND
write-path bisimulations, NOT bug-masking assumptions:

3. INIT fast-forward (dram_stack_controller_ff.sv, dram_stack_blackbox_abs_ff.sv):
   INIT->READY threshold `12'hFFE`->`12'h00E` and inc guard `12'hFFF`->`12'h00F` in
   BOTH M14 and M15. Justification: init_ctr_q is WRITE-PATH-INERT — during ST_INIT all
   write-path regs (txn_*, lat_*, b_fifo_cnt, wr_pending, tag_q, w/r_dispatch) are frozen
   at reset; the only effect of init_ctr_q is gating the single ST_INIT->ST_READY edge.
   Reducing the threshold only SHORTENS the INIT prefix; the reachable READY write-path
   state set is bit-identical. => (a) safety asserts proven here hold on the full model
   (they never depend on prefix length; all proved by induction, prefix-independent);
   (b) reachability covers + mutation CEX found here correspond to real full-model traces
   with a longer INIT prefix prepended. Enabled the non-vacuity covers to fire
   (COV_WRITE_DISPATCH@19, COV_WRITE_DUE@40, COV_B_ENQUEUE@40, COV_M14_READY@17).

4. WRITE_COMMIT_LAT 20->6 (dram_stack_controller_ffm.sv, used ONLY for mutation-CEX
   search). Justification: WRITE_COMMIT_LAT is a pure timing constant; the write-completion
   STRUCTURE (countdown-then-due, op-scoped clear, enqueue-accept) is parametric in it.
   A structural mutation (freeze/off-by-one/drop-on-full/early-credit) breaks the property
   for ANY WCL>=2; a CEX at WCL=6 generalizes to WCL=20. Used only to shrink CEX depth;
   all clean safety proofs use WCL=20 (src_ff/*_ff.sv).

## Round 2 result summary (machine facts)
- FF model (WCL=20), prove -all: L1_WRPEND_BOUND proven; P1, P3_COMMIT, P3_ENABLED_PROGRESS
  proven; P2/P5/P6/P7_DECR/P7_SAT all 64/64 proven (P7_SAT fixed by CORRECTED arm-guard
  = (w_dispatch_valid||r_dispatch_valid)&&ST_READY&&refresh_block_cnt_q==0&&tag_q[5:0]==k).
  0 falsified anywhere.
- Non-vacuity: all 4 write-path covers COVERED (write path reachable) -> vacuity gap CLOSED.
- MW3 mutation CAUGHT: 25-cycle CEX on P3_COMMIT_BOUNDARY.
- AUX_CREDIT (exact conservation n_pre+n_wr_lat+b_fifo_cnt==wr_pending): NOT 1-step
  inductive (transition-preserving on paper; k-induction fails w/o a no-alias +
  disp/lat-consistency strengthening tower). => P4, A_NO_MW4 remain OPEN (need the tower).
- A_NO_MW2 / COVER_MW2: bounded-unreachable (deep BMC to depth ~64, no collision trace);
  NOT machine-proven-unreachable. Harm-immunity IS proven (P2 64/64).
- MW1/MW2/MW4/M7 CEX: NOT produced within budget — design is BMC-hostile (per-unroll
  state explosion, 32GB; MW4/M7 preconditions need a full B-FIFO at depth>80). Induction
  goes undetermined under each mutation (proof breaks) but that is not a concrete CEX.

## Round 3 — STRENGTHENING TOWER attempt (P4 / A_NO_MW4 / A_NO_MW2)
Goal: make AUX_CREDIT 1-step inductive by ruling out unreachable pre-states.
Tower authored & attempted (src_ff/wp_wc_tower_top.sv, wp_wc_joint_top.sv, wp_wc_joint2_top.sv):
  L1 (wr_pending<=8)         : PROVEN (round 2).
  WRPEND_POP (wr_pending==#valid-write-slots) : NOT 1-step inductive in budget; NO CEX.
  DL (active write lat -> dispatched write slot)  : attempted (per-index); NO CEX.
  INJ (distinct active write lat -> distinct slot): NOT inductive in budget; NO CEX.
  NOALIAS (live lat idx not re-armed)             : NOT inductive alone; NO CEX.
  AUX_CREDIT (n_pre+n_wr_lat+b_fifo==wr_pending)   : NOT inductive; NO CEX.
Conjoined single-invariant attempts (mutual recursion closed in IH):
  JOINT_INV = L1&WRPEND_POP&DL&INJ&NOALIAS&AUX_CREDIT      : not closed in 600s/prop (PDR incl.), NO CEX.
  JOINT_INV + TAGIDX(lat_tag[k][5:0]==k) + AGE_BOUND((tag_q-lat_tag[k])<64) : not closed in 500s/prop, NO CEX.

FINDING (precise, forward-progress): every tower invariant is TRUE (zero CEX across
all engine-hours/depths) but NOT dischargeable by k-induction/PDR within a bounded worker
budget. Two concrete residual obstacles identified:
  (R1) ARITHMETIC WEIGHT: the induction STEP carries dual $countones over a 24-bit and a
       64-bit vector plus tag-age arithmetic — the engines cannot close the step in <=600s
       even conjoined. Needs either a bit-level popcount-decomposition lemma or proven
       shadow-counters bound to the popcounts per-index (substantial sub-proof).
  (R2) CROSS-MODULE READ-TIMING for AGE_BOUND: read lat entries clear on M15 tsv_rvalid;
       proving age<64 for reads needs a lemma "M15 returns each armed read tag within
       <=READ_ROW_MISS_LAT(48) cycles", i.e. reasoning INTO the M15 abstract latency pipe
       (a second cross-module inductive lemma).
The AGE_BOUND/TAGIDX terms (the missing strengthening for NOALIAS) WERE identified and
added; remaining gap is (R1)+(R2), each a multi-hour sub-proof of its own.

STATUS of the 3 targets: P4_CREDIT_CONSERVATION, A_NO_MW4_DUEFULL, A_NO_MW2_COLLISION
remain OPEN (machine) — not proven, not falsified; bounded-unreachable evidence only
(deep BMC found no violating trace to depth ~85). NOT re-promotable on these three.

## Round 4 — write-scoped tower + ghost-counter (LANE R1), FINAL of this worker's budget
Applied coordinator's WRITE-scoping insight (mooting R2) + ghost-counter technique.
NEW combos attempted (none a re-run):
  joint3: NOALIAS/AGE write-SCOPED (!lat_rd) + tight carrier AGE_LATCNT(age+lat_cnt<=21).
          -> not closed 500s/prop (Hp N Tri), 0 CEX.
  ghost:  g_out = accepted-not-enqueued writes; events A=aw-accept,E=w_enq_accepted,F=B-pop.
          AUX_ARITH: g_out+b_fifo_cnt==wr_pending  (NO countones) -> NOT 1-step inductive
          in 183s, 0 CEX. G_BIND: g_out==n_pre+n_wr_lat (the single 64-bit countones).

EXACT MINIMAL RESIDUAL (isolated, precise — NOT "provably true"):
  Even the pure-integer AUX_ARITH is not 1-step inductive because k-induction admits the
  pre-state {g_out==0 & w_due_valid}, from which E_enq fires and g_out underflows, breaking
  g_out+b_fifo==wr_pending. That pre-state is excluded ONLY by the integer<->popcount
  BINDING g_out == n_pre + n_wr_lat (G_BIND). G_BIND's induction STEP carries a 64-bit
  $countones over the lat array AND requires write-NOALIAS (no write-arm over a live write
  index) to stay tight across an arm. write-NOALIAS in turn needs the write-age<64 carrier
  (AGE_LATCNT, authored) which is inductive ONLY jointly with AUX_CREDIT (due-held-while-full
  forbidden). The engines (Hp/N/Tri incl. PDR) cannot discharge this mutually-recursive
  STEP with the 64-bit countones inside the budget. NO CEX anywhere (invariants consistent
  with all reachable behavior to depth ~85), but NOT machine-proven.

  The single blocking obligation = "G_BIND STEP with 64-bit countones + write-NOALIAS",
  i.e. prove per-index that each RTL write-lat bit corresponds 1:1 to a ghost membership
  (needs write-NOALIAS so an arm never double-counts) so the popcount==ghost WITHOUT a
  monolithic countones. That per-index bit<->ghost membership proof is the remaining work.

VERDICT: P4_CREDIT_CONSERVATION, A_NO_MW4_DUEFULL, A_NO_MW2_COLLISION remain OPEN (machine).
Not proven, not falsified. Bounded-unreachable evidence only. Typed-formal-debt = the single
G_BIND per-index membership obligation above. User decides.
