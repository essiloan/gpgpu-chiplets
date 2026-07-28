# RTL-C-0019 verification — BLOCKED (minimal blocking surface)

run-1784627172, rtl_candidate_id=RTL-C-0019 (M14=2443ba09, M15=b6e64603). Independent,
fail-closed, no RTL-stage PASS inherited. Verdict: **BLOCKED → no accepted verification
candidate, no test_report.json, no ready-for-synth, no synthesis.**

## Primary actionable finding (route rtl-needs-fix)
**RTL-C-0019-FIND-VERI-1216-INCOMPLETE** (MEDIUM, owner=rtl): the RTL-C-0019 VERI-1216
static-index-safe fix was applied ONLY to the W-FIFO shift (line ~844). The **B-FIFO
(line 954) and R-FIFO (lines 1028, 1040)** shift loops have the IDENTICAL dead-code
`[i+1]` out-of-range pattern and were NOT guarded. JasperGold VERI-1216 still fires on
RTL-C-0019 (now at line 954). Zero-semantic-change `&& i < (DEPTH-1)` guard needed at 4
sites. Handoff: `.handoff/rtl-needs-fix.md`. Fix in next RTL round (RTL-C-0020).

## Co-blockers (verification-owned / formal-debt; also gate ready-for-synth)
1. **Coverage BLOCKED (no DB)** — WP-DRAM build is functional-only (no `--coverage-*`
   flags); WP-LINK/COMPUTE/CTRL/SYS absent from this run. line/branch/toggle all null;
   90/80/70 unevaluable. No new waivers/exclusions permitted (gen-B/TIER).
2. **SYS-001..075 closure BLOCKED** — no RTL-C-0019 requirement records; verified=0,
   open=75. M11/M17/M18 open-by-absence (not counted).
3. **Formal debt OPEN** — G_BIND/P4_CREDIT/A_NO_MW2/A_NO_MW4 stay OPEN/not-proven
   (gate 9). Formal re-bind in-flight (wc_rtlc0019_v3, ~40-min JasperGold job).
4. **MR1-equivalence PENDING** — MR1 (tag_q[5:0] revert) is non-equivalent; catch-
   condition unreachable in observed traffic; gate 7 requires formal equivalence or
   unreachability-over-all-legal-inputs proof (formal lane's determination pending).
5. **WP-{LINK,COMPUTE,CTRL,SYS} TB-compile debt** (pre-existing) blocks coverage
   collection + some SYS-req closure.

## Dynamic core — PASS (does NOT unblock; recorded)
WP-DRAM real-M14+M15 clean build: smoke/S14-S23 PASS; **S18 0-leak (dropped=0)**;
S21 128-read conservation ledger `ar_hs=r_hs=m15_due=m15_ret=m14_clr=128` balances
(S18 "80 reads vs 82 due/emit" = +2 autonomous scrubs in-window); S22 simultaneous-
expiry PASS; S23 high-pressure PASS. Mutations MR2-MR5 + MM15A-E caught (MR1 pending
formal-equivalence). 3 fix surfaces verified (scrub_timer, free-index allocator, M15
scheduler). N-1 serialization bound within contract (no arch-needs-fix). **No functional
rtl-needs-fix from RTL-C-0019 DRAM** — the only rtl item is the VERI-1216-incomplete
formal-elaboration hygiene fix above.

## Flow
verif_flow_state: FAILED_TECHNICAL; dynamic/formal/coverage/release = blocked.
events.jsonl seq 8 RELEASE_BLOCKED.

## Next
`/bba-guru-rtl gpgpu_chiplets` — VERI-1216 index-safe completion (B-FIFO + R-FIFO), RTL-C-0020.
