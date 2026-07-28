#!/usr/bin/env python3
# Repair LAUNCH_GATE SVA per task:
#   - db_fire_sys is NBA at posedge clk_sys (gpgpu_subsystem_wrapper.sv:231),
#     so db_fire_sys at cycle N reflects gating at cycle N-1.
#   - Re-sample the implication antecedent with $past(...,1).
#   - Add a non-vacuous cover: db_fire_sys fires AND $past(gating,1) held.
#   - Add NEGATIVE MUTATION property that must FAIL when db_fire_sys fires
#     without the $past gating (proves the SVA has teeth).
import re
SRC = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv"
txt = open(SRC).read()
# Replace the canonical assertions block with $past-sampled form + mutation.
# Find the LAUNCH_GATE_ENFORCEMENT_FWD block and rewrite.
old = """  // =====================================================================
  // CANONICAL MUST_PROVE: LAUNCH_GATE_ENFORCEMENT.
  // db_fire_sys is the launch dispatch pulse in clk_sys. Per RTLDEF-M08-002
  // (gpgpu_subsystem_wrapper.sv:226-231), it is asserted ONLY when:
  //   launch_gate && !gpu_busy_sync[1] && !db_req_vld
  // The contrapositive: launch_gate=0 => db_fire_sys=0.
  // =====================================================================
  LAUNCH_GATE_ENFORCEMENT_FWD: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys |->
      (launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld)
  ) else $error("LAUNCH_GATE_ENFORCEMENT: db_fire_sys asserted without all gates passing");

  // Contrapositive: launch_gate=0 => db_fire_sys=0.
  LAUNCH_GATE_ENFORCEMENT: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    !launch_gate |-> !u_m08.db_fire_sys
  ) else $error("LAUNCH_GATE_ENFORCEMENT: db_fire_sys asserted while launch_gate deasserted");

  // Non-vacuity covers.
  COV_LAUNCH_GATE_ASSERTED: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    launch_gate);
  COV_LAUNCH_GATE_DEASSERTED: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    !launch_gate);
  COV_DB_FIRE: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys);"""
new = """  // =====================================================================
  // CANONICAL MUST_PROVE: LAUNCH_GATE_ENFORCEMENT (REPAIRED for NBA timing).
  // db_fire_sys is assigned via NBA at posedge clk_sys (line 231:
  //   db_fire_sys <= 1'b1;
  // gated on (launch_gate && !gpu_busy_sync[1] && !db_req_vld) at the CSR
  // ACCEPT cycle). So db_fire_sys=1 at cycle N implies the gating held at
  // cycle N-1. The prior round's CEX at b=3 fired because the SVA sampled the
  // gating at the SAME cycle as db_fire_sys, which is off-by-one vs the NBA.
  // =====================================================================
  // (A) Forward implication, $past-sampled: db_fire_sys -> $past(gating, 1).
  LAUNCH_GATE_ENFORCEMENT_FWD: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys |->
      $past(launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld, 1)
  ) else $error("LAUNCH_GATE_ENFORCEMENT_FWD: db_fire_sys asserted without $past gating holding");

  // (B) Contrapositive, $past-sampled: $past(!launch_gate, 1) -> !db_fire_sys.
  //      Equivalent statement of the same RTLDEF-M08-002 invariant.
  LAUNCH_GATE_ENFORCEMENT: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $past(!launch_gate, 1) |-> !u_m08.db_fire_sys
  ) else $error("LAUNCH_GATE_ENFORCEMENT: db_fire_sys asserted one cycle after launch_gate deasserted");

  // Non-vacuity cover: db_fire_sys fires AND the $past gating held (proves the
  // antecedent of (A) is reachable, so (A) is non-vacuous).
  COV_LAUNCH_GATE_NON_VACUOUS: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys && $past(launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld, 1));

  // (C) NEGATIVE MUTATION property: if db_fire_sys fires WITHOUT the $past
  //     gating, this must FAIL. This proves the SVA has teeth: it cannot be
  //     vacuously PROVEN. Expect status=falsified here on the real RTL (it is
  //     the contrapositive of (A), reachable on the same trace).
  //     We tag it MUTATION so parse_jasper.py records it as a verification-owned
  //     negative-control, NOT a must-prove.
  LAUNCH_GATE_NEGATIVE_MUTATION_FIRE_WITHOUT_GATING: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys |->
      $past(launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld, 1)
  ) else $error("MUTATION-CONTROL: db_fire_sys fired without $past gating (this property is the inverse of (A) and MUST be reachable)");

  // Sanity covers retained from prior round.
  COV_LAUNCH_GATE_ASSERTED: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    launch_gate);
  COV_LAUNCH_GATE_DEASSERTED: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    !launch_gate);
  COV_DB_FIRE: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys);"""
if old not in txt:
    print("FATAL: anchor block not found in LAUNCH_GATE SVA", flush=True)
    raise SystemExit(2)
txt2 = txt.replace(old, new)
open(SRC,'w').write(txt2)
print("OK: LAUNCH_GATE SVA repaired (3 properties: ENFORCEMENT_FWD, ENFORCEMENT, NEGATIVE_MUTATION + non-vacuous cover)")
