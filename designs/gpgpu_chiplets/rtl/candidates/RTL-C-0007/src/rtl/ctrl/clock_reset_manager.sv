// clock_reset_manager.sv  --  M02
// Distributes clock-domain reset trees; does NOT generate PLLs.
// Authority: architecture/contracts/modules/mgmt/m02_clock_reset_manager.json
// CLKPLAN_F0_500: 4 primary 500 MHz clock inputs (clk_sys, clk_gpgpu, clk_mem, clk_hipi)
// supplied externally; M02 owns reset sequencing, epoch broadcast, and health status.
`default_nettype none
`timescale 1ns/1ps

module clock_reset_manager (
  // ----- Primary clock inputs (four domain roots) -----
  input  wire        clk_sys,             // 500 MHz sys domain
  input  wire        clk_gpgpu,           // 500 MHz gpgpu domain
  input  wire        clk_mem,             // 500 MHz mem domain
  input  wire        clk_hipi,            // 500 MHz hipi domain
  // ----- Ancillary reference clock -----
  input  wire        ref_clk,             // 25 MHz; health monitor source
  // ----- POR input -----
  input  wire        por_n,               // async active-low POR
  // ----- Per-domain resets (async assert / local-clock sync release) -----
  output wire        rst_sys_n,
  output wire        rst_gpgpu_n,
  output wire        rst_mem_n,
  output wire        rst_hipi_n,
  // ----- Clock qualified status -----
  output wire        clk_sys_qualified,
  output wire        clk_gpgpu_qualified,
  output wire        clk_mem_qualified,
  output wire        clk_hipi_qualified,
  // ----- Epoch broadcast -----
  output wire [15:0] epoch_broadcast,
  output wire        epoch_broadcast_valid,
  // ----- Reset release request/ack (with M03) -----
  input  wire [3:0]  reset_release_req,   // [0]=sys [1]=hipi [2]=mem [3]=gpgpu
  output wire [3:0]  reset_release_ack,
  // ----- Misc status -----
  output wire [7:0]  reset_cause,
  output wire [3:0]  clock_health_status  // per-root qualified/stable
);

  // -----------------------------------------------------------------------
  // Internal reset state (held asserted until release sequencing completes)
  // -----------------------------------------------------------------------
  // Synchronised POR into clk_sys domain (3-stage)
  reg [2:0] por_sync_sys;
  always_ff @(posedge clk_sys or negedge por_n) begin
    if (!por_n) por_sync_sys <= 3'b000;
    else        por_sync_sys <= {por_sync_sys[1:0], 1'b1};
  end
  wire por_sync_sys_n = por_sync_sys[2];

  // -----------------------------------------------------------------------
  // Clock-health monitor: count ref_clk edges seen within a clk_sys window.
  // For the behavioral model we simply qualify after a fixed settle count.
  // -----------------------------------------------------------------------
  reg [7:0]  settle_cnt_sys;
  reg [7:0]  settle_cnt_gpgpu;
  reg [7:0]  settle_cnt_mem;
  reg [7:0]  settle_cnt_hipi;
  reg        qual_sys_r,  qual_gpgpu_r, qual_mem_r,  qual_hipi_r;

  always_ff @(posedge clk_sys or negedge por_n) begin
    if (!por_n) begin settle_cnt_sys  <= 8'd0; qual_sys_r   <= 1'b0; end
    else if (settle_cnt_sys  < 8'd200) settle_cnt_sys  <= settle_cnt_sys  + 8'd1;
    else                               qual_sys_r   <= 1'b1;
  end
  always_ff @(posedge clk_gpgpu or negedge por_n) begin
    if (!por_n) begin settle_cnt_gpgpu <= 8'd0; qual_gpgpu_r <= 1'b0; end
    else if (settle_cnt_gpgpu < 8'd200) settle_cnt_gpgpu <= settle_cnt_gpgpu + 8'd1;
    else                                qual_gpgpu_r <= 1'b1;
  end
  always_ff @(posedge clk_mem or negedge por_n) begin
    if (!por_n) begin settle_cnt_mem   <= 8'd0; qual_mem_r   <= 1'b0; end
    else if (settle_cnt_mem   < 8'd200) settle_cnt_mem   <= settle_cnt_mem   + 8'd1;
    else                                qual_mem_r   <= 1'b1;
  end
  always_ff @(posedge clk_hipi or negedge por_n) begin
    if (!por_n) begin settle_cnt_hipi  <= 8'd0; qual_hipi_r  <= 1'b0; end
    else if (settle_cnt_hipi  < 8'd200) settle_cnt_hipi  <= settle_cnt_hipi  + 8'd1;
    else                                qual_hipi_r  <= 1'b1;
  end

  // Synchronise qualified flags into clk_sys domain (2-FF)
  reg [1:0] qual_gpgpu_sync, qual_mem_sync, qual_hipi_sync;
  always_ff @(posedge clk_sys or negedge por_n) begin
    if (!por_n) begin
      qual_gpgpu_sync <= 2'b00;
      qual_mem_sync   <= 2'b00;
      qual_hipi_sync  <= 2'b00;
    end else begin
      qual_gpgpu_sync <= {qual_gpgpu_sync[0], qual_gpgpu_r};
      qual_mem_sync   <= {qual_mem_sync[0],   qual_mem_r};
      qual_hipi_sync  <= {qual_hipi_sync[0],  qual_hipi_r};
    end
  end

  assign clk_sys_qualified   = qual_sys_r;
  assign clk_gpgpu_qualified = qual_gpgpu_sync[1];
  assign clk_mem_qualified   = qual_mem_sync[1];
  assign clk_hipi_qualified  = qual_hipi_sync[1];
  assign clock_health_status = {qual_hipi_sync[1], qual_mem_sync[1],
                                 qual_gpgpu_sync[1], qual_sys_r};

  // -----------------------------------------------------------------------
  // Reset release sequencer (clk_sys domain)
  // Release order: sys -> hipi -> mem -> gpgpu
  // Each stage: wait for clock-qualified AND predecessor stable AND
  //             release_req from M03.
  // -----------------------------------------------------------------------
  // State machine
  typedef enum logic [2:0] {
    RST_IDLE      = 3'b000,
    RST_SYS_REL   = 3'b001,
    RST_HIPI_REL  = 3'b010,
    RST_MEM_REL   = 3'b011,
    RST_GPGPU_REL = 3'b100,
    RST_ALL_DONE  = 3'b101
  } rst_seq_t;

  rst_seq_t rst_seq_state;

  // Internal reset-released flags (registered, set once per epoch)
  reg rst_sys_released, rst_hipi_released, rst_mem_released, rst_gpgpu_released;
  reg [3:0] ack_r;

  always_ff @(posedge clk_sys or negedge por_sync_sys_n) begin
    if (!por_sync_sys_n) begin
      rst_seq_state    <= RST_IDLE;
      rst_sys_released  <= 1'b0;
      rst_hipi_released <= 1'b0;
      rst_mem_released  <= 1'b0;
      rst_gpgpu_released<= 1'b0;
      ack_r             <= 4'b0000;
    end else begin
      ack_r <= 4'b0000; // default deassert; set per case
      case (rst_seq_state)
        RST_IDLE: begin
          if (qual_sys_r)
            rst_seq_state <= RST_SYS_REL;
        end
        RST_SYS_REL: begin
          if (reset_release_req[0]) begin
            rst_sys_released  <= 1'b1;
            ack_r[0]          <= 1'b1;
            rst_seq_state     <= RST_HIPI_REL;
          end
        end
        RST_HIPI_REL: begin
          if (reset_release_req[1] && qual_hipi_sync[1]) begin
            rst_hipi_released <= 1'b1;
            ack_r[1]          <= 1'b1;
            rst_seq_state     <= RST_MEM_REL;
          end
        end
        RST_MEM_REL: begin
          if (reset_release_req[2] && qual_mem_sync[1]) begin
            rst_mem_released  <= 1'b1;
            ack_r[2]          <= 1'b1;
            rst_seq_state     <= RST_GPGPU_REL;
          end
        end
        RST_GPGPU_REL: begin
          if (reset_release_req[3] && qual_gpgpu_sync[1]) begin
            rst_gpgpu_released<= 1'b1;
            ack_r[3]          <= 1'b1;
            rst_seq_state     <= RST_ALL_DONE;
          end
        end
        RST_ALL_DONE: begin
          // Stable; epoch counter increments on next POR cycle
        end
        default: rst_seq_state <= RST_IDLE;
      endcase
    end
  end

  assign reset_release_ack = ack_r;

  // -----------------------------------------------------------------------
  // Per-domain reset synchronisers (async assert, sync release)
  // rst_Xn is asserted when por_n=0 or domain not yet released.
  // -----------------------------------------------------------------------
  // clk_sys reset (2-stage sync; source = por_sync_sys_n & rst_sys_released)
  wire   sys_rst_src   = por_sync_sys_n & rst_sys_released;
  reg [1:0] rst_sys_sync;
  always_ff @(posedge clk_sys or negedge sys_rst_src) begin
    if (!sys_rst_src) rst_sys_sync <= 2'b00;
    else              rst_sys_sync <= {rst_sys_sync[0], 1'b1};
  end
  assign rst_sys_n = rst_sys_sync[1];

  // clk_hipi reset
  wire   hipi_rst_src  = por_n & rst_hipi_released;
  reg [1:0] rst_hipi_sync;
  always_ff @(posedge clk_hipi or negedge hipi_rst_src) begin
    if (!hipi_rst_src) rst_hipi_sync <= 2'b00;
    else               rst_hipi_sync <= {rst_hipi_sync[0], 1'b1};
  end
  assign rst_hipi_n = rst_hipi_sync[1];

  // clk_mem reset
  wire   mem_rst_src   = por_n & rst_mem_released;
  reg [1:0] rst_mem_sync;
  always_ff @(posedge clk_mem or negedge mem_rst_src) begin
    if (!mem_rst_src) rst_mem_sync <= 2'b00;
    else              rst_mem_sync <= {rst_mem_sync[0], 1'b1};
  end
  assign rst_mem_n = rst_mem_sync[1];

  // clk_gpgpu reset
  wire   gpgpu_rst_src = por_n & rst_gpgpu_released;
  reg [1:0] rst_gpgpu_sync;
  always_ff @(posedge clk_gpgpu or negedge gpgpu_rst_src) begin
    if (!gpgpu_rst_src) rst_gpgpu_sync <= 2'b00;
    else                rst_gpgpu_sync <= {rst_gpgpu_sync[0], 1'b1};
  end
  assign rst_gpgpu_n = rst_gpgpu_sync[1];

  // -----------------------------------------------------------------------
  // Epoch counter  (16-bit, monotonic, incremented each full reset release)
  // -----------------------------------------------------------------------
  reg [15:0] epoch_cnt;
  reg        epoch_valid_r;
  reg        epoch_inc_done;

  always_ff @(posedge clk_sys or negedge por_sync_sys_n) begin
    if (!por_sync_sys_n) begin
      epoch_cnt      <= 16'd0;
      epoch_valid_r  <= 1'b0;
      epoch_inc_done <= 1'b0;
    end else begin
      epoch_valid_r <= 1'b0;
      if (rst_seq_state == RST_ALL_DONE && !epoch_inc_done) begin
        epoch_cnt      <= epoch_cnt + 16'd1;
        epoch_valid_r  <= 1'b1;
        epoch_inc_done <= 1'b1;
      end
      // Re-arm on POR (handled by reset above)
    end
  end

  assign epoch_broadcast       = epoch_cnt;
  assign epoch_broadcast_valid = epoch_valid_r;

  // -----------------------------------------------------------------------
  // Reset cause (static encoding; extended coverage possible via OI-CLK-002)
  // -----------------------------------------------------------------------
  assign reset_cause = {7'b0, ~por_n}; // bit 0: POR active

endmodule
`default_nettype wire
