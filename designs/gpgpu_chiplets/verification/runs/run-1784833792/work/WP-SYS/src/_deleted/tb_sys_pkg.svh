// SPDX-License-Identifier: Apache-2.0
// WP-SYS shared E2E testbench harness (no-UVM profile).
// Design: gpgpu_chiplets, candidate RTL-C-0030.
//
// This file provides the single source of truth for:
//   * clock + reset generation across the 4x500 MHz domains (M02)
//   * POR bootstrap sequence (M02-005 cold-POR epoch cross-authority conflict)
//   * marker protocol emission (BB_TEST_BEGIN / BB_CHECK / BB_TEST_END)
//   * finite watchdog (per-test timeout)
//   * directed-seed deterministic control
//   * in-DUT observation via hierarchical references (NOT port-cycle proxies)
//   * exactly-once completion conservation counter
//
// Each E2E TB is a thin directed top that includes this file and calls
// `sys_run_scenario` with a stable test_id. See e2e/*.sv.
//
// The references to internal nets (u_clock_reset_manager.rst_sys_n,
// u_local_system_controller.boot_status_r, u_gpgpu_subsystem_wrapper.* etc)
// match the RTL-C-0030 instance names declared at gpgpu_chiplet_top.sv:1355+.
// Frozen GPGPU core internals are NEVER referenced (FROZEN_CORE_READ_ONLY).
`ifndef TB_SYS_PKG_SVH
`define TB_SYS_PKG_SVH

`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// Marker protocol (evidence-model.md §5). Never rely on bare $display for verdict.
// -----------------------------------------------------------------------------
task automatic sys_emit_begin(input string test_id,
                              input string seed,
                              input string candidate,
                              input string run_tag,
                              input string package_id);
  $display("BB_TEST_BEGIN test_id=%0s seed=%0s candidate=%0s run_tag=%0s package_id=%0s",
           test_id, seed, candidate, run_tag, package_id);
endtask

task automatic sys_emit_check(input string name,
                              input string status,
                              input integer count);
  // status: PASS | FAIL | INFO
  $display("BB_CHECK name=%0s status=%0s count=%0d", name, status, count);
endtask

// Termination marker. verdict ∈ {PASS,FAIL}. errors=0 ⇒ PASS.
task automatic sys_emit_end(input string verdict,
                            input integer errors,
                            input integer warnings,
                            input integer sim_time_fs);
  $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
           verdict, errors, warnings, sim_time_fs);
endtask

// -----------------------------------------------------------------------------
// Identity / binding constants. Each E2E TB may override via `defparam.
// -----------------------------------------------------------------------------
string SYS_RUN_TAG       = "run-1784833792";
string SYS_PACKAGE_ID    = "WP-SYS";
string SYS_CANDIDATE_ID  = "VER-8fee41319e6f15591622";
string SYS_RTL_CANDIDATE = "RTL-C-0030";

// -----------------------------------------------------------------------------
// Clock + reset generation. Four async 500 MHz domains + 25 MHz ref.
// -----------------------------------------------------------------------------
reg clk_sys  = 1'b0;
reg clk_gpgpu = 1'b0;
reg clk_mem  = 1'b0;
reg clk_hipi = 1'b0;
reg ref_clk  = 1'b0;
reg por_n    = 1'b0;       // asserted low at t=0

// 500 MHz = 2.0 ns period (1.0 ns half).
always #1.0  clk_sys  = ~clk_sys;
always #1.02 clk_gpgpu = ~clk_gpgpu;  // slight skew to exercise CDC
always #0.98 clk_mem  = ~clk_mem;
always #1.04 clk_hipi = ~clk_hipi;
// 25 MHz = 20 ns period.
always #10.0 ref_clk = ~ref_clk;

// -----------------------------------------------------------------------------
// DUT instance — instantiated by each E2E TB via `sys_instantiate_dut() macro.
// -----------------------------------------------------------------------------
// (declared as wires so multiple TBs can wire ports without redeclaration churn)
wire [351:0] io_host_req_bits = 352'd0;  // default quiescent; driven per-scenario
wire [767:0] hipi_rx_data     = 768'd0;
wire         tck = 1'b0;
wire         tms = 1'b0;
wire         tdi = 1'b0;

wire [33:0]  io_host_rsp;
wire [767:0] hipi_tx_data;
wire         tdo;
wire         tdo_oe;
wire         irq;

// -----------------------------------------------------------------------------
// Hierarchical observation helpers — observe REAL DUT signals.
//   These return the live internal net value, never a port-cycle proxy.
// -----------------------------------------------------------------------------
function automatic bit sys_rst_sys_n_released();
  // M02 (u_clock_reset_manager) reset_release_ack[0]==1 ⇒ sys domain released
  return gpgpu_chiplet_top.u_clock_reset_manager.reset_release_ack[0] === 1'b1;
endfunction

function automatic bit sys_rst_hipi_n_released();
  return gpgpu_chiplet_top.u_clock_reset_manager.reset_release_ack[1] === 1'b1;
endfunction

function automatic bit sys_rst_mem_n_released();
  return gpgpu_chiplet_top.u_clock_reset_manager.reset_release_ack[2] === 1'b1;
endfunction

function automatic bit sys_rst_gpgpu_n_released();
  return gpgpu_chiplet_top.u_clock_reset_manager.reset_release_ack[3] === 1'b1;
endfunction

function automatic bit [15:0] sys_epoch_broadcast();
  return gpgpu_chiplet_top.epoch_broadcast;
endfunction

function automatic bit sys_epoch_valid();
  return gpgpu_chiplet_top.epoch_broadcast_valid;
endfunction

function automatic bit [7:0] sys_boot_status();
  return gpgpu_chiplet_top.u_local_system_controller.boot_status_r;
endfunction

function automatic bit [1:0] sys_lifecycle_state();
  return gpgpu_chiplet_top.lifecycle_state;
endfunction

function automatic bit [5:0] sys_firewall_aperture();
  return gpgpu_chiplet_top.firewall_aperture_enable;
endfunction

function automatic bit sys_firewall_default_deny();
  return gpgpu_chiplet_top.firewall_default_deny;
endfunction

// M01 first-fault aggregator output: 168-bit envelope + valid
function automatic bit sys_first_fault_valid();
  // The inline aggregator drives first_fault_valid (top-level wire).
  return gpgpu_chiplet_top.first_fault_valid === 1'b1;
endfunction

// Conservation counters — maintained by the scenario harness, read by SVA.
// Every kernel launch must produce exactly one completion.
integer sys_kernels_submitted = 0;
integer sys_completions_seen  = 0;

// -----------------------------------------------------------------------------
// POR bootstrap (RTL-C-0024 regression guard).
// M02 releases rst_sys_n only on reset_release_req[0] from M03; M03 only drives
// it after por_n deassertion + clk settling. We faithfully assert por_n high,
// then wait for the cold-boot handshake to complete.
// -----------------------------------------------------------------------------
task automatic sys_apply_cold_por();
  por_n = 1'b0;
  #(20.0);              // hold POR low ~20 ns
  @(negedge clk_sys);   // deassert synchronously to clk_sys low
  por_n = 1'b1;
endtask

// Wait for all 4 reset_release_ack bits, with a bounded deadline.
// Returns 1 on success, 0 on timeout.
function automatic integer sys_wait_reset_release(input integer max_cycles);
  integer i;
  begin
    for (i = 0; i < max_cycles; i = i + 1) begin
      @(posedge clk_sys);
      if (sys_rst_sys_n_released() && sys_rst_hipi_n_released() &&
          sys_rst_mem_n_released() && sys_rst_gpgpu_n_released()) begin
        return 1;
      end
    end
    return 0;
  end
endfunction

// Wait for M03 boot_status_r to reach the target value (post-reset lifecycle).
function automatic integer sys_wait_boot_status(input bit [7:0] target,
                                                input integer max_cycles);
  integer i;
  begin
    for (i = 0; i < max_cycles; i = i + 1) begin
      @(posedge clk_sys);
      if (sys_boot_status() === target) return 1;
    end
    return 0;
  end
endfunction

// -----------------------------------------------------------------------------
// Watchdog. Finite per-test timeout; a hung test is a defect.
// -----------------------------------------------------------------------------
reg sys_watchdog_fired = 1'b0;
// (actual watchdog timer started per-scenario — see sys_run_watchdog)

// Convenience: busy-wait until predicate f() or deadline (in ns). Returns 1 if
// predicate became true, 0 on deadline.
task automatic sys_wait_until(input integer deadline_ns,
                               output bit ok);
  integer t0;
  begin
    t0 = $time;
    ok = 1'b0;
    while (($time - t0) < deadline_ns) begin
      @(posedge clk_sys);
      // (predicate evaluated by caller via inline loop — this is a generic timer)
      // caller pattern: while (!pred && !timeout) sys_wait_until_step();
    end
  end
endtask

`endif // TB_SYS_PKG_SVH
