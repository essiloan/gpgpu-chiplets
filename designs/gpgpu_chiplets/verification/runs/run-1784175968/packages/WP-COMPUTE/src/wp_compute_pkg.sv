// wp_compute_pkg.sv -- WP-COMPUTE shared types and marker helpers
// Package-local; no UVM (ADR-009). Marker protocol per evidence-model.md §5.
`default_nettype none
`timescale 1ns/1ps

package wp_compute_pkg;

  // -----------------------------------------------------------------------
  // Candidate binding (immutable for this run)
  // -----------------------------------------------------------------------
  localparam string VERIF_CANDIDATE = "VER-C-7B25057F1306";
  localparam string RUN_TAG         = "run-1784175968";
  localparam string PACKAGE_ID      = "WP-COMPUTE";

  // -----------------------------------------------------------------------
  // CSR address map (mirrors gpgpu_subsystem_wrapper.sv page-1 doorbell)
  // -----------------------------------------------------------------------
  localparam logic [11:0] DB_WG_ID       = 12'h000;
  localparam logic [11:0] DB_NUM_WF      = 12'h004;
  localparam logic [11:0] DB_WF_SIZE     = 12'h008;
  localparam logic [11:0] DB_START_PC    = 12'h00C;
  localparam logic [11:0] DB_KERNEL_ASID = 12'h010;
  localparam logic [11:0] DB_KSZ_3D_0   = 12'h014;
  localparam logic [11:0] DB_KSZ_3D_1   = 12'h018;
  localparam logic [11:0] DB_KSZ_3D_2   = 12'h01C;
  localparam logic [11:0] DB_CSR_KNL    = 12'h020;
  localparam logic [11:0] DB_VGPR_TOT   = 12'h024;
  localparam logic [11:0] DB_SGPR_TOT   = 12'h028;
  localparam logic [11:0] DB_LDS_TOT    = 12'h02C;
  localparam logic [11:0] DB_VGPR_PER_WF= 12'h030;
  localparam logic [11:0] DB_SGPR_PER_WF= 12'h034;
  localparam logic [11:0] DB_PDS_PER_WF = 12'h038;
  localparam logic [11:0] DB_PDS_BASE   = 12'h03C;
  localparam logic [11:0] DB_GDS_BASE   = 12'h040;
  localparam logic [11:0] DB_GDS_SIZE   = 12'h044;
  localparam logic [11:0] DB_ASID       = 12'h048;
  localparam logic [11:0] DB_FIRE       = 12'h050;
  localparam logic [11:0] STATUS_REG    = 12'h100;
  localparam logic [11:0] RSP_WG_ID_REG = 12'h104;

  // STATUS register bit positions
  localparam int STATUS_BUSY_BIT  = 0;
  localparam int STATUS_FAULT_BIT = 1;
  localparam int STATUS_DONE_BIT  = 2;

  // -----------------------------------------------------------------------
  // Watchdog (finite per FINITE_WATCHDOG policy)
  // -----------------------------------------------------------------------
  localparam int WATCHDOG_CYCLES = 10000; // ~20us @500MHz; tight enough to catch hangs

  // -----------------------------------------------------------------------
  // Descriptor struct (19 doorbell fields + scoreboard key)
  // -----------------------------------------------------------------------
  typedef struct packed {
    logic [31:0] wg_id;
    logic [3:0]  num_wf;
    logic [5:0]  wf_size;
    logic [31:0] start_pc;
    logic [15:0] kernel_asid;
    logic [10:0] ksz_3d_0;
    logic [10:0] ksz_3d_1;
    logic [10:0] ksz_3d_2;
    logic [31:0] csr_knl;
    logic [10:0] vgpr_tot;
    logic [11:0] sgpr_tot;
    logic [17:0] lds_tot;
    logic [10:0] vgpr_per_wf;
    logic [11:0] sgpr_per_wf;
    logic [17:0] pds_per_wf;
    logic [31:0] pds_base;
    logic [31:0] gds_base;
    logic [31:0] gds_size;
    logic [15:0] asid;
  } descriptor_t;

  // -----------------------------------------------------------------------
  // Reference model: exactly-once dispatcher scoreboard entry
  // -----------------------------------------------------------------------
  typedef struct {
    logic [31:0] wg_id;
    logic        dispatched;   // req issued to GPU
    logic        completed;    // rsp received from GPU
    logic        fired_count;  // 1 if fire seen; >1 is a duplicate (exactly-once violation)
  } sb_entry_t;

endpackage
`default_nettype wire
