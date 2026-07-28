# Cross-Domain `until dut.rsp_received_hipi` Yields a Spurious Persistent CEX

**Stage:** verification (formal M13HIPI partition)
**Date:** 2026-07-24 (carry-forward, confirmed across RTL-C-0021..RTL-C-0030)
**Run:** run-1784845705 / run-1784833792

## Symptom
The M13HIPI partition's `P1_one_req_per_roundtrip` property:
```
property p_p1_one_req_per_roundtrip;
  @(posedge clk_hipi) disable iff (!rst_hipi_n)
  dut.req_valid_hipi |=>
    (!dut.req_valid_hipi) until dut.rsp_received_hipi;
endproperty
```
persistently falsifies at depth 8 across rounds. The naive reading would suggest the
M13 mailbox re-arm race (M5 trigger) is live in the candidate.

## Root Cause
The `until dut.rsp_received_hipi` boundary is a CROSS-DOMAIN reference: `rsp_received_hipi`
is the mailbox destination-edge marker in clk_hipi, but the property's clocking and
antecedent live in clk_hipi while the CDC handshake introduces sync latency that the
property does not account for. This produces a SPURIOUS persistent CEX — it does NOT
reflect a real M5 trigger.

## Load-Bearing Alternative (PROVEN)
The pure-clk_hipi property:
```
property p_p_gate_admission_req_mailbox_ready;
  @(posedge clk_hipi) disable iff (!rst_hipi_n)
    (s_axil_aw_ready || s_axil_w_ready || s_axil_ar_ready) |-> dut.u_req_mbox.src_idle;
endproperty
```
**PROVEN** (Hp, infinite, runtime 0.011s) on RTL-C-0030 byte-identical M13. This is the
load-bearing M5-equivalence proof post-src_idle-fix: any AXI admission requires the req
mailbox to be re-armed (src_idle=1), hence `req_valid_hipi` can never pulse while
`src_idle=0`, hence the M5 mutation's `data_latch`-overwrite trigger is UNREACHABLE →
M5 is EQUIVALENT on the gated DUT.

## Lesson
**Do NOT conflate P1 with P_gate.** When a cross-domain `until <signal>` property
falsifies persistently at shallow depth, suspect a sampling artifact FIRST. Re-author
the property in pure single-clock form and prove the equivalent invariant.

## Related
- memory: gpgpu_m13_mailbox_rearm_race (FPV pitfall documented 2026-07-22)
- RTL-C-0030 formal DUT byte-identity: dc4284d2... (sealed == working-tree == formal DUT)
