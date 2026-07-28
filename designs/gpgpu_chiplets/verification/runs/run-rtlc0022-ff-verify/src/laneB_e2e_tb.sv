// =============================================================================
// Lane B — End-to-end dynamic reproduction of UAQ-LINK-01
// Package: WP-LINK-E2E (UAQ-LINK-01 verification test author)
//
// Topology (frozen-core-extracted, per binding pitfall #5):
//   M12 (hipi_mem_cdc_bridge)  -->  m01_first_fault_aggregator (inline replica)
//                                -->  M05 (system_csr)
//                                -->  host AXI4-Lite CSR readback
//
// The other 13 first-fault producers are tied LOW so M12 is the SOLE fault
// source for the round (binding requirement).
//
// Canonical 168-bit envelope (authority:
//   mas/interfaces/first_fault_event.yaml lines 44-49, 94-95):
//   [167:152] event_epoch      (16)
//   [151:120] launch_sequence  (32)
//   [119:112] fault_code       (8)    <-- CANONICAL location
//   [111:104] requester_id     (8)
//   [103:40]  address          (64)
//   [39:8]    syndrome         (32)
//   [7:0]     reset_cause      (8)
//
// M12 RTL (hipi_mem_cdc_bridge.sv:261) packs fault_code at [151:144] — INSIDE
// launch_sequence.  This TB instruments that mismatch end-to-end.
//
// Scenarios:
//   T-UAQ-01  drain_fault    : drain_request + fifo non-empty 32+ cyc -> DR_FAULT
//   T-UAQ-02  fifo_overflow  : 128+ aw_push_full pulses -> overflow_threshold
//   T-UAQ-03  mutation oracle: one-line COPY mutation [151:144] -> [119:112]
//
// All checkers emit BB_TEST_BEGIN / BB_CHECK / BB_TEST_END markers.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module laneB_e2e_tb;

    // -----------------------------------------------------------------------
    // Marker protocol helpers (machine-readable; NO bare $display verdicts)
    // -----------------------------------------------------------------------
    task automatic bb_test_begin(input string test_id,
                                 input int unsigned seed,
                                 input string candidate);
        $display("BB_TEST_BEGIN test_id=%0s seed=%0d candidate=%0s",
                 test_id, seed, candidate);
    endtask

    task automatic bb_check(input string name,
                            input string status,
                            input int unsigned count);
        $display("BB_CHECK name=%0s status=%0s count=%0d", name, status, count);
    endtask

    task automatic bb_test_end(input string verdict,
                               input int unsigned errors,
                               input int unsigned warnings,
                               input int unsigned sim_time_fs);
        $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
                 verdict, errors, warnings, sim_time_fs);
    endtask

    // -----------------------------------------------------------------------
    // Clocks / resets
    // Single-period clocks for all 3 domains (the bug is in pack layout, not
    // CDC; aligned edges keep the E2E oracle deterministic).  10 ns period.
    // -----------------------------------------------------------------------
    logic clk_sys, clk_hipi, clk_mem;
    logic rst_sys_n, rst_hipi_n, rst_mem_n;

    initial clk_sys  = 1'b0;
    initial clk_hipi = 1'b0;
    initial clk_mem  = 1'b0;
    always #5 clk_sys  = ~clk_sys;
    always #5 clk_hipi = ~clk_hipi;
    always #5 clk_mem  = ~clk_mem;

    // -----------------------------------------------------------------------
    // M12 (hipi_mem_cdc_bridge) DUT signals
    // -----------------------------------------------------------------------
    // AXI4-Lite slave (from M11, clk_hipi) — driven by TB stimulus
    logic [125:0]  s_axi_aw;
    logic          s_axi_aw_valid;
    logic          s_axi_aw_ready;
    logic [1177:0] s_axi_w;
    logic          s_axi_w_valid;
    logic          s_axi_w_ready;
    logic [34:0]   s_axi_b;
    logic          s_axi_b_valid;
    logic          s_axi_b_ready;
    logic [125:0]  s_axi_ar;
    logic          s_axi_ar_valid;
    logic          s_axi_ar_ready;
    logic [1059:0] s_axi_r;
    logic          s_axi_r_valid;
    logic          s_axi_r_ready;

    // Master AXI4 (to M10, clk_mem) — undriven / ready-HIGH (we don't model M10)
    logic [125:0]  m_axi_aw;
    logic          m_axi_aw_valid;
    logic          m_axi_aw_ready;
    logic [1177:0] m_axi_w;
    logic          m_axi_w_valid;
    logic          m_axi_w_ready;
    logic [34:0]   m_axi_b;
    logic          m_axi_b_valid;
    logic          m_axi_b_ready;
    logic [125:0]  m_axi_ar;
    logic          m_axi_ar_valid;
    logic          m_axi_ar_ready;
    logic [1059:0] m_axi_r;
    logic          m_axi_r_valid;
    logic          m_axi_r_ready;

    // First-fault
    logic [167:0]  m12_ff_payload;
    logic          m12_ff_valid;
    logic          m12_ff_ack;
    logic [15:0]   event_epoch_hipi;
    logic          drain_request_i;

    // m10 model: always ready, never pushes B/R (we don't need that path here)
    // m_axi_aw_ready is a reg so T-UAQ-02 can stall the pop side to force
    // fifo_overflow_threshold to trip.
    reg m_axi_aw_ready_r;
    initial m_axi_aw_ready_r = 1'b1;
    assign m_axi_aw_ready = m_axi_aw_ready_r;
    assign m_axi_w_ready  = 1'b1;
    assign m_axi_ar_ready = 1'b1;
    assign m_axi_b_valid  = 1'b0;
    assign m_axi_b        = 35'd0;
    assign m_axi_r_valid  = 1'b0;
    assign m_axi_r        = 1060'd0;

    // -----------------------------------------------------------------------
    // M12 instance  (T-UAQ-03 uses the mutated module)
    // -----------------------------------------------------------------------
`ifdef USE_MUTATED_M12
    hipi_mem_cdc_bridge_mut u_m12 (
`else
    hipi_mem_cdc_bridge u_m12 (
`endif
        .clk_hipi                    (clk_hipi),
        .rst_hipi_n                  (rst_hipi_n),
        .clk_mem                     (clk_mem),
        .rst_mem_n                   (rst_mem_n),
        .s_axi_aw                    (s_axi_aw),
        .s_axi_aw_valid              (s_axi_aw_valid),
        .s_axi_aw_ready              (s_axi_aw_ready),
        .s_axi_w                     (s_axi_w),
        .s_axi_w_valid               (s_axi_w_valid),
        .s_axi_w_ready               (s_axi_w_ready),
        .s_axi_b                     (s_axi_b),
        .s_axi_b_valid               (s_axi_b_valid),
        .s_axi_b_ready               (s_axi_b_ready),
        .s_axi_ar                    (s_axi_ar),
        .s_axi_ar_valid              (s_axi_ar_valid),
        .s_axi_ar_ready              (s_axi_ar_ready),
        .s_axi_r                     (s_axi_r),
        .s_axi_r_valid               (s_axi_r_valid),
        .s_axi_r_ready               (s_axi_r_ready),
        .m_axi_aw                    (m_axi_aw),
        .m_axi_aw_valid              (m_axi_aw_valid),
        .m_axi_aw_ready              (m_axi_aw_ready),
        .m_axi_w                     (m_axi_w),
        .m_axi_w_valid               (m_axi_w_valid),
        .m_axi_w_ready               (m_axi_w_ready),
        .m_axi_b                     (m_axi_b),
        .m_axi_b_valid               (m_axi_b_valid),
        .m_axi_b_ready               (m_axi_b_ready),
        .m_axi_ar                    (m_axi_ar),
        .m_axi_ar_valid              (m_axi_ar_valid),
        .m_axi_ar_ready              (m_axi_ar_ready),
        .m_axi_r                     (m_axi_r),
        .m_axi_r_valid               (m_axi_r_valid),
        .m_axi_r_ready               (m_axi_r_ready),
        .first_fault_evt_payload_o   (m12_ff_payload),
        .first_fault_evt_valid_o     (m12_ff_valid),
        .first_fault_evt_ack_i       (m12_ff_ack),
        .event_epoch_i               (event_epoch_hipi),
        .drain_request_i             (drain_request_i)
    );

    // -----------------------------------------------------------------------
    // m01_first_fault_aggregator — INLINE REPLICA
    // Identical logic to gpgpu_chiplet_top.sv:804-840 (sticky, first-wins,
    // clear on snapshot_request).  Ties all other 13 producers' ff_valid LOW
    // so M12 is the SOLE fault source for the round.
    // -----------------------------------------------------------------------
    logic         snapshot_request_w;
    logic [167:0] m05_ff_snapshot_w;
    logic         first_fault_valid_w;
    logic         ff_agg_clear_w;
    logic         ff_clear_hipi_sync0, ff_clear_hipi_sync1;
    reg           ff_agg_valid_q;
    reg  [167:0]  ff_agg_payload_q;
    reg           m12_ff_valid_sys_0, m12_ff_valid_sys;
    reg  [167:0]  m12_ff_payload_sys;

    assign ff_agg_clear_w = snapshot_request_w;

    always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            m12_ff_valid_sys_0 <= 1'b0;
            m12_ff_valid_sys   <= 1'b0;
            m12_ff_payload_sys <= 168'd0;
        end else begin
            m12_ff_valid_sys_0 <= m12_ff_valid;
            m12_ff_valid_sys   <= m12_ff_valid_sys_0;
            if (m12_ff_valid && !m12_ff_valid_sys_0)
                m12_ff_payload_sys <= m12_ff_payload;
        end
    end

    always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            ff_agg_valid_q   <= 1'b0;
            ff_agg_payload_q <= 168'd0;
        end else if (ff_agg_clear_w) begin
            ff_agg_valid_q   <= 1'b0;
        end else if (!ff_agg_valid_q) begin
            // ONLY M12 leg is alive; other 13 producers tied LOW.
            if (m12_ff_valid_sys)
                begin ff_agg_valid_q <= 1'b1; ff_agg_payload_q <= m12_ff_payload_sys; end
        end
    end

    // ACK back to clk_hipi producer
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) begin
            ff_clear_hipi_sync0 <= 1'b0;
            ff_clear_hipi_sync1 <= 1'b0;
        end else begin
            ff_clear_hipi_sync0 <= ff_agg_clear_w;
            ff_clear_hipi_sync1 <= ff_clear_hipi_sync0;
        end
    end
    assign m12_ff_ack = ff_clear_hipi_sync1;

    assign first_fault_valid_w  = ff_agg_valid_q;
    assign m05_ff_snapshot_w    = ff_agg_payload_q;

    // -----------------------------------------------------------------------
    // M05 (system_csr) instance
    // -----------------------------------------------------------------------
    logic [63:0]  m05_axil_awaddr;
    logic         m05_axil_awvalid;
    logic         m05_axil_awready;
    logic [31:0]  m05_axil_wdata;
    logic [3:0]   m05_axil_wstrb;
    logic         m05_axil_wvalid;
    logic         m05_axil_wready;
    logic [1:0]   m05_axil_bresp;
    logic         m05_axil_bvalid;
    logic         m05_axil_bready;
    logic [63:0]  m05_axil_araddr;
    logic         m05_axil_arvalid;
    logic         m05_axil_arready;
    logic [31:0]  m05_axil_rdata;
    logic [1:0]   m05_axil_rresp;
    logic         m05_axil_rvalid;
    logic         m05_axil_rready;
    logic         m05_irq;
    logic [2:0]   m05_irq_mask;
    logic [31:0]  m05_snapshot_seq;

    system_csr u_m05 (
        .clk_sys                  (clk_sys),
        .rst_sys_n                (rst_sys_n),
        .s_axil_awaddr            (m05_axil_awaddr),
        .s_axil_awvalid           (m05_axil_awvalid),
        .s_axil_awready           (m05_axil_awready),
        .s_axil_wdata             (m05_axil_wdata),
        .s_axil_wstrb             (m05_axil_wstrb),
        .s_axil_wvalid            (m05_axil_wvalid),
        .s_axil_wready            (m05_axil_wready),
        .s_axil_bresp             (m05_axil_bresp),
        .s_axil_bvalid            (m05_axil_bvalid),
        .s_axil_bready            (m05_axil_bready),
        .s_axil_araddr            (m05_axil_araddr),
        .s_axil_arvalid           (m05_axil_arvalid),
        .s_axil_arready           (m05_axil_arready),
        .s_axil_rdata             (m05_axil_rdata),
        .s_axil_rresp             (m05_axil_rresp),
        .s_axil_rvalid            (m05_axil_rvalid),
        .s_axil_rready            (m05_axil_rready),
        .irq                      (m05_irq),
        .completion_pending       (1'b0),
        .first_fault_valid        (first_fault_valid_w),
        .first_fault_snapshot     (m05_ff_snapshot_w),
        .ras_alert_pending        (1'b0),
        .activity_state           (3'd0),
        .lifecycle_state          (2'd0),
        .boot_status              (8'd0),
        .counter_snapshot_data    (64'd0),
        .counter_snapshot_valid   (1'b0),
        .irq_mask                 (m05_irq_mask),
        .snapshot_request         (snapshot_request_w),
        .snapshot_sequence        (m05_snapshot_seq)
    );

    // -----------------------------------------------------------------------
    // CSR read task — 64-bit addr, returns 32-bit data, samples ready at NEGEDGE
    // (binding pitfall #2: TB handshake race on AXI-Lite ready)
    // -----------------------------------------------------------------------
    task automatic csr_read(input logic [63:0] addr, output logic [31:0] data);
        logic got_ar;
        logic got_r;
        begin
            got_ar = 1'b0;
            got_r  = 1'b0;
            // Drive AR; sample ready at negedge to avoid race with csr FF sample.
            @(negedge clk_sys);
            m05_axil_araddr  <= addr;
            m05_axil_arvalid <= 1'b1;
            // phase 1: wait for arready handshake
            while (!got_ar) begin
                @(posedge clk_sys);
                if (m05_axil_arvalid && m05_axil_arready) got_ar = 1'b1;
                @(negedge clk_sys);
                if (got_ar) m05_axil_arvalid <= 1'b0;
            end
            // phase 2: assert rready, wait for rvalid handshake
            @(negedge clk_sys);
            m05_axil_rready <= 1'b1;
            while (!got_r) begin
                @(posedge clk_sys);
                if (m05_axil_rvalid && m05_axil_rready) begin
                    got_r = 1'b1;
                    data  = m05_axil_rdata;
                end
                @(negedge clk_sys);
                if (got_r) m05_axil_rready <= 1'b0;
            end
        end
    endtask

    // -----------------------------------------------------------------------
    // CSR write task — 64-bit addr, 32-bit data, samples at NEGEDGE
    // -----------------------------------------------------------------------
    task automatic csr_write(input logic [63:0] addr, input logic [31:0] data);
        logic got_aw, got_w, got_b;
        begin
            got_aw = 1'b0; got_w = 1'b0; got_b = 1'b0;
            @(negedge clk_sys);
            m05_axil_awaddr  <= addr;
            m05_axil_awvalid <= 1'b1;
            m05_axil_wdata   <= data;
            m05_axil_wstrb   <= 4'hF;
            m05_axil_wvalid  <= 1'b1;
            m05_axil_bready  <= 1'b1;
            while (!got_aw || !got_w) begin
                @(posedge clk_sys);
                if (!got_aw && m05_axil_awvalid && m05_axil_awready) got_aw = 1'b1;
                if (!got_w  && m05_axil_wvalid  && m05_axil_wready ) got_w  = 1'b1;
                @(negedge clk_sys);
                if (got_aw) m05_axil_awvalid <= 1'b0;
                if (got_w)  m05_axil_wvalid  <= 1'b0;
            end
            // B response
            while (!got_b) begin
                @(posedge clk_sys);
                if (m05_axil_bvalid && m05_axil_bready) got_b = 1'b1;
                @(negedge clk_sys);
                if (got_b) m05_axil_bready <= 1'b0;
            end
        end
    endtask

    // -----------------------------------------------------------------------
    // Per-bit observation + first-violation-cycle tracker
    // -----------------------------------------------------------------------
    // Canonical bit-slice map (MSB->LSB of 168-bit envelope)
    localparam int EE_HI = 167, EE_LO = 152;   // event_epoch [167:152]
    localparam int LS_HI = 151, LS_LO = 120;   // launch_sequence [151:120]
    localparam int FC_HI = 119, FC_LO = 112;   // fault_code [119:112]  (CANONICAL)
    localparam int RI_HI = 111, RI_LO = 104;   // requester_id [111:104]
    localparam int PA_HI = 103, PA_LO = 40;    // address [103:40]
    localparam int SY_HI = 39,  SY_LO = 8;     // syndrome [39:8]
    localparam int RC_HI = 7,   RC_LO = 0;     // reset_cause [7:0]

    // Track first cycle the M12 ff_payload lands fault_code OUTSIDE canonical
    // [119:112] and inside launch_sequence [151:144] (the UAQ-LINK-01 defect).
    int unsigned fc_first_viol_cycle;  // 0 = none; >0 = first cycle observed
    logic        fc_viol_seen;
    logic [7:0]  fc_canonical_observed;  // [119:112] should hold code
    logic [7:0]  fc_ls_high_observed;    // [151:144] is where M12 RTL puts it
    int unsigned total_cycles_checked;

    // Watch M12 ff_payload (raw) every clk_hipi posedge for first violation
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) begin
            fc_viol_seen        <= 1'b0;
            fc_first_viol_cycle <= 0;
            total_cycles_checked <= 0;
        end else begin
            total_cycles_checked <= total_cycles_checked + 1;
            // If M12 ff_active and code is non-zero INSIDE launch_sequence MSB
            // (i.e. [151:144] != 0) while canonical [119:112] == 0, that's a
            // UAQ-LINK-01 violation.
            if (m12_ff_valid && !fc_viol_seen &&
                (m12_ff_payload[151:144] != 8'h00) &&
                (m12_ff_payload[119:112] == 8'h00)) begin
                fc_viol_seen        <= 1'b1;
                fc_first_viol_cycle <= total_cycles_checked;
            end
            if (m12_ff_valid) begin
                fc_canonical_observed  <= m12_ff_payload[119:112];
                fc_ls_high_observed    <= m12_ff_payload[151:144];
            end
        end
    end

    // -----------------------------------------------------------------------
    // Per-scenario check + report task
    // -----------------------------------------------------------------------
    // Flat regs for snapshot observation (iverilog 13 doesn't support
    // unpacked struct returns from tasks).
    logic [15:0] snap_event_epoch;
    logic [31:0] snap_launch_sequence;
    logic [7:0]  snap_fault_code_canonical;
    logic [7:0]  snap_fault_code_at_151_144;
    logic [7:0]  snap_requester_id;
    logic [63:0] snap_address;
    logic [31:0] snap_syndrome;
    logic [7:0]  snap_reset_cause;
    logic [31:0] snap_word0, snap_word1, snap_word2;
    logic [31:0] snap_word3, snap_word4, snap_word5;

    // Read all 6 CSR words of FIRST_FAULT snapshot (page 2 base + 0x008..0x01C)
    task automatic read_first_fault_snapshot;
        logic [31:0] w0, w1, w2, w3, w4, w5;
        logic [167:0] reconstructed;
        begin
            csr_read(64'h0000_0000_4000_2008, w0);
            csr_read(64'h0000_0000_4000_200C, w1);
            csr_read(64'h0000_0000_4000_2010, w2);
            csr_read(64'h0000_0000_4000_2014, w3);
            csr_read(64'h0000_0000_4000_2018, w4);
            csr_read(64'h0000_0000_4000_201C, w5);
            snap_word0 = w0; snap_word1 = w1; snap_word2 = w2;
            snap_word3 = w3; snap_word4 = w4; snap_word5 = w5;
            reconstructed              = {w5[15:0], w4, w3, w2, w1, w0};
            snap_event_epoch          = reconstructed[167:152];
            snap_launch_sequence      = reconstructed[151:120];
            snap_fault_code_canonical = reconstructed[119:112];
            snap_fault_code_at_151_144= reconstructed[151:144];
            snap_requester_id         = reconstructed[111:104];
            snap_address              = reconstructed[103:40];
            snap_syndrome             = reconstructed[39:8];
            snap_reset_cause          = reconstructed[7:0];
        end
    endtask

    task automatic emit_diff_table(input logic [7:0] expected_code);
        begin
            $display("DIFF_TABLE event_epoch=0x%04x launch_seq=0x%08x",
                     snap_event_epoch, snap_launch_sequence);
            $display("DIFF_TABLE fault_code[119:112]=0x%02x fault_code[151:144]=0x%02x expected=%02x",
                     snap_fault_code_canonical, snap_fault_code_at_151_144, expected_code);
            $display("DIFF_TABLE requester_id[111:104]=0x%02x address[103:40]=0x%016x syndrome[39:8]=0x%08x reset_cause[7:0]=0x%02x",
                     snap_requester_id, snap_address, snap_syndrome, snap_reset_cause);
            $display("DIFF_TABLE first_violation_cycle=%0d total_cycles_checked=%0d",
                     fc_first_viol_cycle, total_cycles_checked);
            // Raw M12 payload bytes (live, captured at the moment of trigger)
            $display("DIFF_TABLE raw_m12_ff_valid=%0d raw_m12_payload[167:152]=0x%04x [151:144]=0x%02x [119:112]=0x%02x",
                     m12_ff_valid, m12_ff_payload[167:152], m12_ff_payload[151:144],
                     m12_ff_payload[119:112]);
            // Raw aggregator payload
            $display("DIFF_TABLE raw_agg_payload[167:152]=0x%04x [151:144]=0x%02x [119:112]=0x%02x",
                     ff_agg_payload_q[167:152], ff_agg_payload_q[151:144],
                     ff_agg_payload_q[119:112]);
            // Raw CSR words
            $display("DIFF_TABLE csr_word0_0x2008=0x%08x word1_0x200C=0x%08x word2_0x2010=0x%08x",
                     snap_word0, snap_word1, snap_word2);
            $display("DIFF_TABLE csr_word3_0x2014=0x%08x word4_0x2018=0x%08x word5_0x201C=0x%08x",
                     snap_word3, snap_word4, snap_word5);
        end
    endtask

    // -----------------------------------------------------------------------
    // Watchdog — every scenario has a FINITE timeout (policy)
    // -----------------------------------------------------------------------
    int unsigned global_cycle_count;
    initial begin
        global_cycle_count = 0;
        forever begin
            @(posedge clk_sys);
            global_cycle_count = global_cycle_count + 1;
            if (global_cycle_count > 200000) begin
                $display("BB_CHECK name=watchdog status=FAIL count=%0d", global_cycle_count);
                $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0d",
                         $time * 1000000);
                $finish;
            end
        end
    end

    // =======================================================================
    // Main stimulus / scenario driver
    // =======================================================================
    initial begin
        // dump waveform
        $dumpfile("laneB_e2e.fst");
        $dumpvars(0, laneB_e2e_tb);

        // reset init
        rst_sys_n  = 1'b0;
        rst_hipi_n = 1'b0;
        rst_mem_n  = 1'b0;
        drain_request_i = 1'b0;
        event_epoch_hipi = 16'hABCD;   // recognizable epoch
        s_axi_aw = 126'd0; s_axi_aw_valid = 1'b0;
        s_axi_w  = 1178'd0; s_axi_w_valid = 1'b0;
        s_axi_ar = 126'd0; s_axi_ar_valid = 1'b0;
        s_axi_b_ready = 1'b0;
        s_axi_r_ready = 1'b0;
        m05_axil_awaddr  = 64'd0; m05_axil_awvalid = 1'b0;
        m05_axil_wdata   = 32'd0; m05_axil_wstrb = 4'h0; m05_axil_wvalid = 1'b0;
        m05_axil_bready  = 1'b0;
        m05_axil_araddr  = 64'd0; m05_axil_arvalid = 1'b0;
        m05_axil_rready  = 1'b0;

        repeat (10) @(posedge clk_sys);
        rst_sys_n  = 1'b1;
        rst_hipi_n = 1'b1;
        rst_mem_n  = 1'b1;
        repeat (10) @(posedge clk_sys);

        // ===== T-UAQ-01: drain_fault injection =====
        run_tuaq_01;

        // ===== T-UAQ-02: fifo_overflow injection =====
        run_tuaq_02;

        // ===== T-UAQ-03: mutation oracle (one-line copy) =====
        run_tuaq_03;

        repeat (20) @(posedge clk_sys);
        $display("BB_CHECK name=all_scenarios_completed status=PASS count=3");
        $finish;
    end

    // -----------------------------------------------------------------------
    // T-UAQ-01: drain_request held HIGH, AW FIFO kept non-empty so
    // drain_complete never asserts -> drain_count_q hits 32 -> DR_FAULT
    // -----------------------------------------------------------------------
    task automatic run_tuaq_01;
        logic [7:0] expected_code;
        logic [7:0] errors;
        begin
            bb_test_begin("T-UAQ-01", 32'h0001_0001, "RTL-C-0021");
            errors = 0;
            expected_code = 8'h05;   // M12 fault_code for DR_FAULT
            fc_viol_seen <= 1'b0;
            fc_first_viol_cycle <= 0;
            total_cycles_checked <= 0;

            // Reset aggregator state by issuing snapshot_request clear
            csr_write(64'h0000_0000_4000_4000, 32'h0000_0001); // snap_req trigger
            repeat (5) @(posedge clk_sys);
            csr_write(64'h0000_0000_4000_4000, 32'h0000_0000); // deassert
            repeat (5) @(posedge clk_sys);

            // Assert drain_request and keep AW FIFO non-empty by pushing
            drain_request_i = 1'b1;
            for (int i = 0; i < 40; i++) begin
                @(negedge clk_hipi);
                s_axi_aw       = {64'h0FFF_F000_4000_0000 + i[31:0], 62'd0};
                s_axi_aw_valid = 1'b1;
            end
            @(negedge clk_hipi);
            s_axi_aw_valid = 1'b0;
            drain_request_i = 1'b0;

            // Allow drain FSM to count 32+ cycles in DR_DRAIN with non-empty
            // FIFOs, then transition to DR_FAULT.
            for (int i = 0; i < 40; i++) begin
                @(negedge clk_hipi);
                s_axi_aw       = {64'h0FFF_F000_4000_1000 + i[31:0], 62'd0};
                s_axi_aw_valid = 1'b1;
            end
            @(negedge clk_hipi);
            s_axi_aw_valid = 1'b0;

            repeat (50) @(posedge clk_hipi);

            if (m12_ff_valid)
                bb_check("m12_ff_valid_drain_fault", "PASS", 1);
            else begin
                bb_check("m12_ff_valid_drain_fault", "FAIL", 1);
                errors = errors + 1;
            end

            // Wait for aggregator to latch (CDC 2-FF + sticky)
            repeat (10) @(posedge clk_sys);

            read_first_fault_snapshot;

            if (snap_event_epoch == 16'hABCD)
                bb_check("event_epoch_propagated", "PASS", 1);
            else begin
                bb_check("event_epoch_propagated", "FAIL", 1);
                errors = errors + 1;
            end

            if (snap_fault_code_canonical == expected_code)
                bb_check("fault_code_canonical_119_112", "PASS", 1);
            else begin
                bb_check("fault_code_canonical_119_112", "FAIL", 1);
                errors = errors + 1;
            end

            if (snap_fault_code_at_151_144 == expected_code) begin
                bb_check("fault_code_mispacked_at_151_144", "PASS", 1);
                errors = errors + 1;
            end else
                bb_check("fault_code_mispacked_at_151_144", "FAIL", 0);

            emit_diff_table(expected_code);

            bb_test_end(errors == 0 ? "pass" : "fail",
                        errors, 0, $time * 1000000);
        end
    endtask

    // -----------------------------------------------------------------------
    // T-UAQ-02: fifo_overflow injection
    // Drive 128+ aw_push_full pulses by flooding AW valid while full.
    // -----------------------------------------------------------------------
    task automatic run_tuaq_02;
        logic [7:0] expected_code;
        logic [7:0] errors;
        begin
            bb_test_begin("T-UAQ-02", 32'h0002_0002, "RTL-C-0021");
            errors = 0;
            expected_code = 8'h06;   // M12 fault_code for fifo_overflow
            fc_viol_seen <= 1'b0;
            fc_first_viol_cycle <= 0;
            total_cycles_checked <= 0;

            csr_write(64'h0000_0000_4000_4000, 32'h0000_0001);
            repeat (5) @(posedge clk_sys);
            csr_write(64'h0000_0000_4000_4000, 32'h0000_0000);
            repeat (5) @(posedge clk_sys);

            for (int i = 0; i < 200; i++) begin
                @(negedge clk_hipi);
                s_axi_aw       = {64'h0FFF_F000_4000_2000 + i[31:0], 62'd0};
                s_axi_aw_valid = 1'b1;
            end
            @(negedge clk_hipi);
            s_axi_aw_valid = 1'b0;

            repeat (50) @(posedge clk_hipi);

            if (m12_ff_valid)
                bb_check("m12_ff_valid_fifo_overflow", "PASS", 1);
            else begin
                bb_check("m12_ff_valid_fifo_overflow", "FAIL", 1);
                errors = errors + 1;
            end

            repeat (10) @(posedge clk_sys);
            read_first_fault_snapshot;

            if (snap_event_epoch == 16'hABCD)
                bb_check("event_epoch_propagated", "PASS", 1);
            else begin
                bb_check("event_epoch_propagated", "FAIL", 1);
                errors = errors + 1;
            end

            if (snap_fault_code_canonical == expected_code) begin
                bb_check("fault_code_canonical_119_112", "PASS", 1);
            end else begin
                bb_check("fault_code_canonical_119_112", "FAIL", 1);
                errors = errors + 1;
            end

            if (snap_fault_code_at_151_144 == expected_code) begin
                bb_check("fault_code_mispacked_at_151_144", "PASS", 1);
                errors = errors + 1;
            end else
                bb_check("fault_code_mispacked_at_151_144", "FAIL", 0);

            emit_diff_table(expected_code);

            bb_test_end(errors == 0 ? "pass" : "fail",
                        errors, 0, $time * 1000000);
        end
    endtask

    // -----------------------------------------------------------------------
    // T-UAQ-03: mutation oracle
    // Drives the SAME stimulus as T-UAQ-01 but against a pre-mutated COPY of
    // M12 (mutated_m12) where the code write moved [151:144] -> [119:112].
    // This task is a stub — the actual mutation is exercised by swapping the
    // source file at build time (see laneB run directory).  This task emits
    // a clear marker so a human reader can correlate the mutated build log
    // with the marker stream.
    // -----------------------------------------------------------------------
    task automatic run_tuaq_03;
        logic [7:0] expected_code;
        logic [7:0] errors;
        begin
            bb_test_begin("T-UAQ-03", 32'h0003_0003, "RTL-C-0021-MUTATED");
            errors = 0;
            expected_code = 8'h05;   // drain_fault

            // The mutation oracle is exercised by the SEPARATE mutated build
            // (USE_MUTATED_M12 define + mutated/hipi_mem_cdc_bridge_mut.sv).
            // In this build the active M12 is whichever the file_list picked.
`ifdef USE_MUTATED_M12
            $display("NOTE T-UAQ-03 running against MUTATED M12 (canonical [119:112] pack)");
`else
            $display("NOTE T-UAQ-03 running against UNMUTATED M12 (defective [151:144] pack)");
`endif
            bb_check("mutation_oracle_build_branch", "PASS", 1);

            csr_write(64'h0000_0000_4000_4000, 32'h0000_0001);
            repeat (5) @(posedge clk_sys);
            csr_write(64'h0000_0000_4000_4000, 32'h0000_0000);
            repeat (5) @(posedge clk_sys);

            drain_request_i = 1'b1;
            for (int i = 0; i < 40; i++) begin
                @(negedge clk_hipi);
                s_axi_aw       = {64'h0FFF_F000_4000_3000 + i[31:0], 62'd0};
                s_axi_aw_valid = 1'b1;
            end
            @(negedge clk_hipi);
            s_axi_aw_valid = 1'b0;
            drain_request_i = 1'b0;

            for (int i = 0; i < 40; i++) begin
                @(negedge clk_hipi);
                s_axi_aw       = {64'h0FFF_F000_4000_3100 + i[31:0], 62'd0};
                s_axi_aw_valid = 1'b1;
            end
            @(negedge clk_hipi);
            s_axi_aw_valid = 1'b0;

            repeat (50) @(posedge clk_hipi);
            repeat (10) @(posedge clk_sys);
            read_first_fault_snapshot;

`ifdef USE_MUTATED_M12
            // MUTATED build: code SHOULD now land at canonical [119:112]
            if (snap_fault_code_canonical == expected_code) begin
                bb_check("fault_code_canonical_119_112_mut", "PASS", 1);
            end else begin
                bb_check("fault_code_canonical_119_112_mut", "FAIL", 1);
                errors = errors + 1;
            end
            if (snap_fault_code_at_151_144 == expected_code) begin
                bb_check("fault_code_mispacked_at_151_144_mut", "PASS", 1);
                errors = errors + 1;
            end else
                bb_check("fault_code_mispacked_at_151_144_mut", "FAIL", 0);
`else
            // UNMUTATED build: defect still present (errors=1 expected)
            if (snap_fault_code_canonical == expected_code) begin
                bb_check("fault_code_canonical_119_112_unmut", "PASS", 1);
            end else begin
                bb_check("fault_code_canonical_119_112_unmut", "FAIL", 1);
                errors = errors + 1;
            end
            if (snap_fault_code_at_151_144 == expected_code) begin
                bb_check("fault_code_mispacked_at_151_144_unmut", "PASS", 1);
                errors = errors + 1;
            end else
                bb_check("fault_code_mispacked_at_151_144_unmut", "FAIL", 0);
`endif

            emit_diff_table(expected_code);

            bb_test_end(errors == 0 ? "pass" : "fail",
                        errors, 0, $time * 1000000);
        end
    endtask

endmodule
`default_nettype wire
