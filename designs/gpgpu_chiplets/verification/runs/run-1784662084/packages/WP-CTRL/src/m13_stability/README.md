// M13 candidate-stability testbench (Verilator C++ --timing) for RTL-C-0021
//
// Independent verification-owned re-derivation of M13 defect-set closure:
//   DEFECT-1 (MAILBOX-ONESHOT) — closed if mailbox re-arms on >=2nd accepted txn
//   DEFECT-2 (INFLIGHT-NO-EXIT) — closed if MS_INFLIGHT exits via functional response,
//                                  NOT via 32-cycle drain-abort FATAL, on legal traffic
//
// All handshake drivers sample `ready` on the NEGEDGE (race-free idiom; the DUT's
// combinational s_axil_*_ready drops on the same posedge it samples the handshake).
//
// Marker protocol (binding):
//   BB_TEST_BEGIN test_id=... seed=... candidate=RTL-C-0021 package=WP-CTRL run_tag=run-1784662084
//   BB_CHECK name=... status=PASS|FAIL count=...
//   BB_TEST_END verdict=PASS|FAIL errors=... warnings=... sim_time_fs=...
// NEVER a bare $display/printf verdict.
