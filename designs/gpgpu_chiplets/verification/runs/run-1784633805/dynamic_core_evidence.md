# V-dynamic-core evidence — RTL-C-0020, run-1784633805

Coordinator re-ran the WP-DRAM core directly (real M14+M15, clean build, Verilator
--binary --timing --public-flat-rw -CFLAGS -fcoroutines, --public-flat-rw hierarchical
observation — no port proxies). Confirmed on RTL-C-0020 bytes (M14=abbb8ad6, M15=b6e64603).

## Core regression (gate 5) — ALL PASS, identical sim_times to RTL-C-0019
smoke, S14 (8W BREADY-low), S16 (simultaneous enq/deq), S17 (RDATA integrity),
S18 (80-read tag-wrap), S21 (128-read + conservation ledger), S22 (simultaneous-expiry),
S23 (high-pressure fill). (S15/S19/S20 also pass — validated in the RTL-C-0020 seal round.)

## S18 ledger (gate 5 host-vs-autonomous conservation)
`became_due=82 ret_pulses=82 simul_expire_events=4 dropped=0 leaked_lat=0`.
- 80 = host reads; +2 = autonomous scrubs in-window (scrub_timer correctly ~every 4096
  cyc). became_due/ret_pulses count READ+SCRUB jointly.
- Autonomous-scrub tracked separately (scrub emits NO host R/B — S19 PASS). 
- **0 loss, 0 duplicate, 0 orphan, 0 cross-class routing.**

## Coverage of gate 5 scenarios
- 80/128-read wrap: S18/S21. simultaneous-expiry: S22. allocator-exhaustion/high-pressure:
  S23. B/R long backpressure: S14 (8W BREADY-low)/S15 (RREADY-low). mixed read/write/scrub:
  S16/S19. (T18 hardened random: carried verification-owned debt.)

## Carried verification-owned blockers (NOT RTL-C-0020 regressions)
- **WP-LINK/COMPUTE/CTRL/SYS TB-compile debt** (PROCASSWIRE/BADVLTPRAGMA/frozen-core stub
  port miss/build-no-log): pre-existing; block the full 6-WP+E2E dynamic + coverage
  collection from those packages.
- **T18 hardened random** driver: carried.

## Dynamic-core verdict
DRAM dynamic core SEAL-READY (S18 0-leak dropped=0, regression + ledger pass). No
rtl-needs-fix from RTL-C-0020 DRAM. The FIFO gate-3 restructure (RTL-C-0019→C0020) is
behaviorally identical (identical sim_times) — auxiliary evidence for the C0019→C0020
equivalence (the formal lane owns the machine equivalence proof).
