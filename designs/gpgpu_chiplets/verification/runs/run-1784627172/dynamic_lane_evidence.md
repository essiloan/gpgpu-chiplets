# V-lane-A (dynamic) evidence — RTL-C-0019, run-1784627172

Coordinator re-ran the WP-DRAM core directly (real M14+M15, clean build, Verilator
--binary --timing --public-flat-rw -CFLAGS -fcoroutines, --public-flat-rw hierarchical
observation — no port proxies). Confirmed on RTL-C-0019 bytes (M14=2443ba09, M15=b6e64603).

## Core regression (re-confirmed post-rebind)
- smoke: PASS
- S14, S15, S16, S17, S18, S19, S20: PASS (validated in the RTL seal round; S18 re-run here PASS)
- S18X (128-wrap): PASS  •  S21 (128-read + conservation ledger): PASS
- S22 (M15 simultaneous-expiry serialization): PASS  •  S23 (high-pressure fill): PASS

## S18 ledger explanation (gate 4): "80 host reads vs 82 became_due/ret_pulses"
Witness on clean S18: `became_due=82 ret_pulses=82 simul_expire_events=4 dropped=0 leaked_lat=0`.
- **80** = host reads (AR-accepted, OP_READ).
- **+2** = autonomous scrubs (OP_SCRUB) that happened to mature in M15 during the S18
  window (scrub_timer now correctly fires ~every 4096 cyc; 2 fell in-window). The
  `became_due`/`ret_pulses` witness counts READ + SCRUB jointly (both return tsv_rvalid).
- **Per-category conservation (S21 ledger, all-balanced)**: host-read chain
  `ar_hs=128 == r_hs=128 == m15_due_rd=128 == m15_ret=128 == m14_clr_rd=128`;
  autonomous-scrub tracked separately (scrub emits NO host R/B — S19 PASS confirms).
- **0 cross-class misroute, 0 lost, 0 duplicate, 0 orphan** (dropped=0, leaked_lat=0).

## 3 fix surfaces (gate 5)
1. **scrub_timer_q**: confirmed holds/reloads 4096 (13-bit). hs_scrub over a long sim
   is small (~74-148), NOT the 148560 of the pre-fix flood. No continuous fire.
2. **free-index allocator**: arms only !lat_valid entries (N1 SVA never fires on clean);
   backpressures on !lat_free_valid (pool 64 >> max armed ~33, never deadlocks); all 3
   arm sites (read/write/scrub) route through dispatch_lat_idx (no bypass).
3. **M15 completion scheduler**: simultaneous-due stays pending (lat_due_q), one RR-emit
   per cycle, clears ONLY the picked entry, round-robin (no starvation), tag/type/data
   conserved. S22 (deliberate convergence) PASS with dropped=0.

## M15 N-1 serialization bound (gate 6)
N simultaneous expiries complete in ≤N cycles (Stage B emits one/cycle). Worst case
N=LAT_PIPE_DEPTH=64 → +63 cycles. Read latency budget: M15 24/48 + ≤63 serialization
= ≤111 cyc, within queue_age 200-cycle threshold and the epoch/drain contracts. No
read-timeout/service-bound/epoch-drain=1088 violation found → no arch-needs-fix. (Lane-B
formal to confirm the N-1 bound machine-wise.)

## Mutations (gate 7) — clean PASS baseline; non-equivalent mutants CAUGHT
- MR2 (overwrite-live): CAUGHT (N1 SVA "arming live scrub index 0").
- MR3 (wrong-tag): CAUGHT (leak).  MR4/MR5 (wrong-return/retire): CAUGHT (completion-token SVA).
- MM15A (overwrite-drop): CAUGHT (S18 fail/leak).  MM15B/C/D/E: CAUGHT (prior round).
- **MR1 (tag_q[5:0] revert)**: NOT caught by dynamic oracles. Dynamic-lane assessment:
  MR1 is NON-equivalent (differs from clean when tag_q[5:0] collides), but the collision
  requires an M15 read response latency >64 tag-advances, which under correct M15 timing
  (24/48 + bounded serialization, ≤1 dispatch/cycle) is unreachable in observed traffic.
  **Per gate 7, MR1's benign/equivalent determination is FORMAL's call** (equivalence or
  unreachability-over-all-legal-inputs proof) — dynamic does NOT declare it benign.

## Verification-owned TB-compile debt (carried, NOT RTL-C-0019 regressions, separate packages)
WP-LINK / WP-COMPUTE / WP-CTRL / WP-SYS TB-compile failures (PROCASSWIRE /
BADVLTPRAGMA / frozen-core stub port miss / build-no-log). These block coverage
collection from those packages and some SYS-req closure. They are pre-existing
verification-owned TB debt, not introduced by RTL-C-0019. (Lane-A regression subagent
began fixes but did not complete; carried to the verification-owned backlog.)

## Dynamic-lane verdict
DRAM dynamic core SEAL-READY (S18 0-leak dropped=0, regression + ledger pass, 3 fix
surfaces verified, mutations caught). Open dynamic items: WP-{LINK,COMPUTE,CTRL,SYS}
TB-compile fixes (coverage-impacting, verification-owned) + MR1 formal-equivalence
(formal lane). No rtl-needs-fix from RTL-C-0019 DRAM.
