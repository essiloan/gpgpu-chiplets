# S2 BID/RID Oracle Must Track a Queue, Not the Live AWID/ARID Signal

**Stage:** verification (WP-DRAM TB-author)
**Date:** 2026-07-24
**Run:** run-1784845705 (RTL-C-0030 rework)
**Finding-id:** FINDING-WP-DRAM-VB02-01 (RESOLVED)

## Symptom
After the VB-02 fix (remove per-test `$finish`) let all 7 WP-DRAM tests execute, the S2
checker (`tb_wp_dram_scoreboard.sv:214`) reported `bid_mm=3..4` and `rid_mm=26` across
T_BID_RID_CONSERVE / T_LAT_NO_ALIAS / T_RANDOM_TRAFFIC. Three candidate root causes were
hypothesized: (a) RTL M14 BID/RID conservation defect, (b) scoreboard S2 oracle too strict,
(c) directed-test ID-reuse wrap.

## Root Cause
**(b) TB oracle bug** — the S2 checker compared `axi_bid != axi_awid` at the cycle of
`bvalid && bready` retire. But `axi_awid` is the LIVE bus signal at retire time, not the
AWID of the transaction being retired. AXI4 permits the bus to carry a different AWID
at retire time (the manager may have already moved on to the next transaction). After
the TB's `do_write` task completed, `axi_awid` was NOT reset; the B retire for the write
happened later when the live `axi_awid` no longer corresponded to the retired transaction.

## RTL Verification (NOT an RTL defect)
M14 uses a true FIFO discipline (`b_fifo_id_q[i] <= b_fifo_id_q[i+1]` on pop,
`dram_stack_controller.sv:1012-1015`). BID returned = head-of-queue = ID of oldest
queued write, in retire order. RTL is correct.

## Fix
Author a corrected S2 oracle that:
- Tracks `awid_fifo_q[$]` / `arid_fifo_q[$]`.
- At AW accept: `awid_fifo_q.push_back(axi_awid)`.
- At B retire: `bid_expected = awid_fifo_q.pop_front(); if (axi_bid != bid_expected) bid_mismatch_cnt++`.
- Symmetric for AR/R.

## Differential Proof (machine-visible)
On the SAME traffic that the legacy oracle flagged `bid_mm=3..4, rid_mm=26`, the
corrected queue oracle reports `bid_mm=0, rid_mm=0`. A NEW directed test
(T_BID_RID_INORDER_FIFO) with 3 distinct AWIDs 0xA1/0xA2/0xA3 issued back-to-back
(no inter-write B-wait) produces legacy `bid_mm=6` but corrected `bid_mm=0`.

## Lesson
**An AXI B/R checker MUST compare BID/RID against the corresponding retire slot
(tracked via a queue of accepted AWIDs/ARIDs), not against the live AWID/ARID signal.**
The live-signal comparison is a TB bug that masquerades as a conservation defect and
can block a release for weeks if the RTL driver isn't read first.

## Related
- vb03_wp_dram_scoreboard.sv:.corrected oracle
- wp_wcompletion_fpv_top (formal M14 B-FIFO lemma — RTL proof of in-order retire)
- memory: dont-dismiss-failing-assertions-as-tb-timing (read the RTL driver first)
