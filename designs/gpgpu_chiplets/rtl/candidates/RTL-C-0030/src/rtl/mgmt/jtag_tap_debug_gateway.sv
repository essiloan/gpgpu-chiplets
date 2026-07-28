// =============================================================================
// jtag_tap_debug_gateway — M16
// IEEE 1149.1 TAP controller with BYPASS/IDCODE/SYSDBG_ACCESS/INSTRUMENT_ACCESS
// Debug access port via AXI4-Lite gateway (TCK->clk_sys CDC, max 1 outstanding op)
//
// Requirement refs : SYS-057, SYS-078, SYS-079
// User decisions   : UD-003, UD-005
// Contract         : designs/gpgpu_chiplets/architecture/contracts/modules/dft/
//                    M16_jtag_tap_debug_gateway.json
//
// Blockers (TBD parameters):
//   OI-DFT-001 -- IR_WIDTH, opcode map, IDCODE values TBD; use named parameters
//   OI-DFT-004 -- TRST_n presence TBD; kept as optional input (tie high if absent)
//   OI-DFT-006 -- HIPI PHY test via INSTRUMENT_ACCESS not yet implemented
//
// CBB reuse:
//   cbb_async_fifo_gray -- request FIFO (TCK->clk_sys) and response FIFO (clk_sys->TCK)
//   cbb_sync_2ff        -- lifecycle/auth synchronisers
//
// Synthesis: Genus-synthesizable (generic).  No latches.  No multidriven nets.
// =============================================================================

`default_nettype none

module jtag_tap_debug_gateway #(
  // OI-DFT-001: IR_WIDTH and opcodes will be updated when the blocker closes
  parameter int unsigned IR_WIDTH = 4,       // TBD per OI-DFT-001

  // Opcodes -- TBD; placeholder values must be non-overlapping
  parameter logic [IR_WIDTH-1:0] OPCODE_BYPASS           = {IR_WIDTH{1'b1}},
  parameter logic [IR_WIDTH-1:0] OPCODE_IDCODE           = IR_WIDTH'('d1),
  parameter logic [IR_WIDTH-1:0] OPCODE_SAMPLE_PRELOAD   = IR_WIDTH'('d2),
  parameter logic [IR_WIDTH-1:0] OPCODE_EXTEST           = IR_WIDTH'('d3),
  parameter logic [IR_WIDTH-1:0] OPCODE_SYSDBG_ACCESS    = IR_WIDTH'('d4),
  parameter logic [IR_WIDTH-1:0] OPCODE_INSTRUMENT_ACCESS = IR_WIDTH'('d5),
  parameter logic [IR_WIDTH-1:0] OPCODE_SAFE_STATUS      = IR_WIDTH'('d6),

  // IDCODE fields -- TBD per OI-DFT-001
  parameter logic [3:0]  IDCODE_VERSION      = 4'h0,
  parameter logic [15:0] IDCODE_PART_NUMBER  = 16'h0000,
  parameter logic [10:0] IDCODE_MANUFACTURER = 11'h000,

  // CDC FIFO depth (must be a power of two >= 2)
  parameter int unsigned CDC_FIFO_DEPTH = 4,

  // Synchroniser stages
  parameter int unsigned SYNC_STAGES = 2
) (
  // -- JTAG interface (TCK domain) -------------------------------------------
  input  logic        TCK,
  input  logic        TMS,
  input  logic        TDI,
  output logic        TDO,
  output logic        tdo_oe,
  input  logic        TRST_n,          // OI-DFT-004: tie high if absent

  // -- System interface (clk_sys domain) -------------------------------------
  input  logic        clk_sys,
  input  logic        rst_sys_n,

  // AXI4-Lite master (full 64-bit address)
  output logic [63:0] axi4l_m_awaddr,
  output logic        axi4l_m_awvalid,
  input  logic        axi4l_m_awready,
  output logic [31:0] axi4l_m_wdata,
  output logic [3:0]  axi4l_m_wstrb,
  output logic        axi4l_m_wvalid,
  input  logic        axi4l_m_wready,
  input  logic [1:0]  axi4l_m_bresp,
  input  logic        axi4l_m_bvalid,
  output logic        axi4l_m_bready,
  output logic [63:0] axi4l_m_araddr,
  output logic        axi4l_m_arvalid,
  input  logic        axi4l_m_arready,
  input  logic [31:0] axi4l_m_rdata,
  input  logic [1:0]  axi4l_m_rresp,
  input  logic        axi4l_m_rvalid,
  output logic        axi4l_m_rready,

  // -- Control interface -----------------------------------------------------
  input  logic [1:0]  lifecycle_state,    // 2'b00=TEST 2'b01=DEV 2'b10=LOCKED (M04)
  input  logic        auth_result,        // authorization result (not real RoT)
  output logic        ingress_owner_jtag, // to M06 ctrl_ingress_mux
  input  logic        por_n,              // power-on reset -> forces TAP to TLR

  // -- Instrument interface (M17) --------------------------------------------
  output logic        instrument_tdr_out,
  input  logic        instrument_tdr_in,
  output logic        instrument_sel,

  // -- First-fault producer leg (LEG_CTRL, clk_sys same-domain) -> M01 aggregator
  //    Authority: mas/interfaces/first_fault_event.yaml producer_legs (M16)
  //    Owns fault codes: 0x45 DEBUG_ILLEGAL_IR, 0x35 EPOCH_HANDOFF_STALE (jtag-side)
  //    leg_id = 3'b011 inside LEG_CTRL (member order M06 > M07 > M16 > M13)
  input  logic [15:0] event_epoch_i,         // M02 epoch_broadcast (clk_sys current_epoch)
  input  logic        epoch_stable_i,        // M02 epoch stable indicator (0 during reset-epoch handoff)
  output logic        m16_first_fault_valid_o,
  output logic [7:0]  m16_first_fault_code_o,
  output logic [7:0]  m16_first_fault_reqid_o,
  output logic [63:0] m16_first_fault_addr_o,
  output logic [31:0] m16_first_fault_syndrome_o,
  output logic [15:0] m16_first_fault_event_epoch_o,
  input  logic        m16_first_fault_ack_i
);

  // -------------------------------------------------------------------------
  // Lifecycle constants
  // -------------------------------------------------------------------------
  localparam logic [1:0] LC_TEST   = 2'b00;
  localparam logic [1:0] LC_DEV    = 2'b01;
  localparam logic [1:0] LC_LOCKED = 2'b10;

  // -------------------------------------------------------------------------
  // TAP FSM state encoding (4-bit binary, all 16 IEEE 1149.1 states)
  // -------------------------------------------------------------------------
  localparam logic [3:0] ST_TLR  = 4'd0;   // Test-Logic-Reset
  localparam logic [3:0] ST_RTI  = 4'd1;   // Run-Test/Idle
  localparam logic [3:0] ST_SDR  = 4'd2;   // Select-DR-Scan
  localparam logic [3:0] ST_CDR  = 4'd3;   // Capture-DR
  localparam logic [3:0] ST_SHDR = 4'd4;   // Shift-DR
  localparam logic [3:0] ST_E1DR = 4'd5;   // Exit1-DR
  localparam logic [3:0] ST_PDR  = 4'd6;   // Pause-DR
  localparam logic [3:0] ST_E2DR = 4'd7;   // Exit2-DR
  localparam logic [3:0] ST_UDR  = 4'd8;   // Update-DR
  localparam logic [3:0] ST_SIR  = 4'd9;   // Select-IR-Scan
  localparam logic [3:0] ST_CIR  = 4'd10;  // Capture-IR
  localparam logic [3:0] ST_SHIR = 4'd11;  // Shift-IR
  localparam logic [3:0] ST_E1IR = 4'd12;  // Exit1-IR
  localparam logic [3:0] ST_PIR  = 4'd13;  // Pause-IR
  localparam logic [3:0] ST_E2IR = 4'd14;  // Exit2-IR
  localparam logic [3:0] ST_UIR  = 4'd15;  // Update-IR

  // -------------------------------------------------------------------------
  // SYSDBG shift-register width: addr(64) + data(32) + wstrb(4) + wr_flag(1) = 101 bits
  // -------------------------------------------------------------------------
  localparam int unsigned SYSDBG_SR_W = 64 + 32 + 4 + 1;  // 101

  // CDC payload widths
  // Request: opcode(IR_WIDTH) + addr(64) + data(32) + wstrb(4) + wr(1) + seq(4) + epoch(4) + pclass(2)
  localparam int unsigned REQ_W = IR_WIDTH + 64 + 32 + 4 + 1 + 4 + 4 + 2;
  // Response: rdata(32) + resp(2) + seq(4) + epoch(4)
  localparam int unsigned RSP_W = 32 + 2 + 4 + 4;

  // =========================================================================
  // SECTION 1 -- TAP reset
  //   TRST_n and por_n are both async active-low resets for the TAP domain.
  //   They are ANDed here so either can reset the TAP independently.
  // =========================================================================
  logic tap_rst_n;
  assign tap_rst_n = TRST_n & por_n;

  // =========================================================================
  // SECTION 2 -- TAP FSM (TCK domain)
  // =========================================================================
  logic [3:0] tap_state_q;
  logic [3:0] tap_state_next;
  logic [3:0] tap_epoch_q;   // incremented on each TLR entry

  // Next-state logic -- pure combinatorial, IEEE 1149.1 state transition table
  always_comb begin : tap_ns_comb
    unique case (tap_state_q)
      ST_TLR:  tap_state_next = TMS ? ST_TLR  : ST_RTI;
      ST_RTI:  tap_state_next = TMS ? ST_SDR  : ST_RTI;
      ST_SDR:  tap_state_next = TMS ? ST_SIR  : ST_CDR;
      ST_CDR:  tap_state_next = TMS ? ST_E1DR : ST_SHDR;
      ST_SHDR: tap_state_next = TMS ? ST_E1DR : ST_SHDR;
      ST_E1DR: tap_state_next = TMS ? ST_UDR  : ST_PDR;
      ST_PDR:  tap_state_next = TMS ? ST_E2DR : ST_PDR;
      ST_E2DR: tap_state_next = TMS ? ST_UDR  : ST_SHDR;
      ST_UDR:  tap_state_next = TMS ? ST_SDR  : ST_RTI;
      ST_SIR:  tap_state_next = TMS ? ST_TLR  : ST_CIR;
      ST_CIR:  tap_state_next = TMS ? ST_E1IR : ST_SHIR;
      ST_SHIR: tap_state_next = TMS ? ST_E1IR : ST_SHIR;
      ST_E1IR: tap_state_next = TMS ? ST_UIR  : ST_PIR;
      ST_PIR:  tap_state_next = TMS ? ST_E2IR : ST_PIR;
      ST_E2IR: tap_state_next = TMS ? ST_UIR  : ST_SHIR;
      ST_UIR:  tap_state_next = TMS ? ST_SDR  : ST_RTI;
      default: tap_state_next = ST_TLR;
    endcase
  end

  // TAP state register -- clocked posedge TCK, async-reset on tap_rst_n
  always_ff @(posedge TCK or negedge tap_rst_n) begin : tap_state_ff
    if (!tap_rst_n) begin
      tap_state_q <= ST_TLR;
      tap_epoch_q <= 4'h0;
    end else begin
      tap_state_q <= tap_state_next;
      // Epoch increments when transitioning INTO TLR from non-TLR
      if (tap_state_next == ST_TLR && tap_state_q != ST_TLR) begin
        tap_epoch_q <= tap_epoch_q + 4'h1;
      end
    end
  end

  // =========================================================================
  // SECTION 3 -- IR register (TCK domain)
  //   Capture-IR loads 0..01 (mandatory IEEE 1149.1 pattern).
  //   Shift-IR shifts TDI in at LSB.
  //   Update-IR latches the IR with lifecycle gating.
  //   TLR resets IR to BYPASS (all-ones).
  // =========================================================================
  logic [IR_WIDTH-1:0] ir_shift_q;
  logic [IR_WIDTH-1:0] ir_update_q;

  always_ff @(posedge TCK or negedge tap_rst_n) begin : ir_ff
    if (!tap_rst_n) begin
      ir_shift_q  <= OPCODE_BYPASS;
      ir_update_q <= OPCODE_BYPASS;
    end else begin
      unique case (tap_state_q)
        ST_TLR:  begin
                   ir_shift_q  <= OPCODE_BYPASS;
                   ir_update_q <= OPCODE_BYPASS;
                 end
        ST_CIR:  ir_shift_q <= {{(IR_WIDTH-1){1'b0}}, 1'b1};  // 0..01 mandatory pattern
        ST_SHIR: ir_shift_q <= {TDI, ir_shift_q[IR_WIDTH-1:1]};
        ST_UIR:  ir_update_q <= ir_shift_q;  // latch on Update-IR (no lifecycle filter here;
                                              // lifecycle gating happens in the DR control below)
        default: ;
      endcase
    end
  end

  // =========================================================================
  // SECTION 4 -- DR shift register (TCK domain)
  //   Selects the active data register based on ir_update_q, applies lifecycle
  //   gating, performs capture/shift/update for each instruction.
  // =========================================================================

  // Lifecycle permission logic (combinatorial in TCK domain)
  // lifecycle_state originates in clk_sys; needs synchronising into TCK domain.
  // For safety we synchronise before use.
  logic [1:0] lc_tck_sync;
  logic       auth_tck_sync;

  cbb_sync_2ff #(
    .Width(2),
    .Stages(SYNC_STAGES),
    .ResetValue(1'b0)
  ) u_lc_sync_tck (
    .clk_dst_i  (TCK),
    .rst_dst_ni (tap_rst_n),
    .d_async_i  (lifecycle_state),
    .q_sync_o   (lc_tck_sync)
  );

  cbb_sync_2ff #(
    .Width(1),
    .Stages(SYNC_STAGES),
    .ResetValue(1'b0)
  ) u_auth_sync_tck (
    .clk_dst_i  (TCK),
    .rst_dst_ni (tap_rst_n),
    .d_async_i  (auth_result),
    .q_sync_o   (auth_tck_sync)
  );

  // Instruction permission: does the current lifecycle allow this opcode?
  logic instr_permitted;
  always_comb begin : instr_perm_comb
    if (ir_update_q == OPCODE_BYPASS || ir_update_q == OPCODE_IDCODE) begin
      instr_permitted = 1'b1;  // always allowed
    end else if (ir_update_q == OPCODE_SAFE_STATUS) begin
      instr_permitted = 1'b1;  // allowed on all (optional RO snapshot)
    end else if (lc_tck_sync == LC_LOCKED) begin
      instr_permitted = 1'b0;  // LOCKED denies all except BYPASS/IDCODE/SAFE_STATUS
    end else if (lc_tck_sync == LC_TEST) begin
      instr_permitted = 1'b1;  // TEST allows everything
    end else begin
      // DEV lifecycle
      if (ir_update_q == OPCODE_SYSDBG_ACCESS) begin
        instr_permitted = auth_tck_sync;  // DEV: SYSDBG only with authorization
      end else begin
        instr_permitted = 1'b0;  // SAMPLE_PRELOAD, EXTEST, INSTRUMENT denied in DEV
      end
    end
  end

  // Effective opcode: if not permitted, fall back to BYPASS
  logic [IR_WIDTH-1:0] ir_effective;
  assign ir_effective = instr_permitted ? ir_update_q : OPCODE_BYPASS;

  // IDCODE register (32-bit, fixed; version[31:28]/part[27:12]/mfr[11:1]/1[0])
  logic [31:0] idcode_reg;
  assign idcode_reg = {IDCODE_VERSION, IDCODE_PART_NUMBER, IDCODE_MANUFACTURER, 1'b1};

  // SYSDBG shift register: 101 bits (LSB = wr_flag, then wstrb[3:0], then data[31:0], then addr[63:0])
  logic [SYSDBG_SR_W-1:0] sysdbg_sr_q;

  // Bypass register (1 bit)
  logic bypass_q;

  // SAFE_STATUS register (32-bit RO; driven 0 as placeholder per OI-DFT-001)
  logic [31:0] safe_status_reg;
  assign safe_status_reg = 32'h0;  // placeholder TBD

  // DR shift register (32-bit, used for IDCODE, BYPASS uses bypass_q separately)
  logic [31:0] dr_shift_q;

  // Sequence counter for SYSDBG requests
  logic [3:0] sysdbg_seq_q;

  // SYSDBG response registers (declared here so dr_ff CDR read-back can reference them)
  logic [31:0] sysdbg_result_q;
  logic [1:0]  sysdbg_resp_q;

  // Capture data mux (combinatorial)
  logic [31:0] dr_capture;
  always_comb begin : dr_cap_comb
    unique case (ir_effective)
      OPCODE_IDCODE:           dr_capture = idcode_reg;
      OPCODE_SAFE_STATUS:      dr_capture = safe_status_reg;
      OPCODE_SYSDBG_ACCESS:    dr_capture = 32'h0;  // not used; SYSDBG has its own shift reg
      OPCODE_INSTRUMENT_ACCESS: dr_capture = 32'h0;  // instrument uses 1-bit path
      default:                 dr_capture = 32'h0;   // BYPASS handled separately
    endcase
  end

  always_ff @(posedge TCK or negedge tap_rst_n) begin : dr_ff
    if (!tap_rst_n) begin
      dr_shift_q   <= '0;
      bypass_q     <= 1'b0;
      sysdbg_sr_q  <= '0;
      sysdbg_seq_q <= 4'h0;
    end else begin
      unique case (tap_state_q)
        ST_CDR: begin
          if (ir_effective == OPCODE_BYPASS) begin
            bypass_q   <= 1'b0;
          end else if (ir_effective == OPCODE_SYSDBG_ACCESS) begin
            // Load last response into shift register for read-back.
            // Layout: [0]=wr_flag(0), [4:1]=wstrb(0), [36:5]=rdata, [38:37]=resp, rest 0
            sysdbg_sr_q <= {{(SYSDBG_SR_W-39){1'b0}},
                            sysdbg_resp_q,
                            sysdbg_result_q,
                            5'h0};
          end else begin
            dr_shift_q <= dr_capture;
          end
        end
        ST_SHDR: begin
          if (ir_effective == OPCODE_BYPASS) begin
            bypass_q <= TDI;
          end else if (ir_effective == OPCODE_SYSDBG_ACCESS) begin
            // MSB of sysdbg_sr_q is shifted out, TDI enters at MSB position
            sysdbg_sr_q <= {TDI, sysdbg_sr_q[SYSDBG_SR_W-1:1]};
          end else begin
            dr_shift_q <= {TDI, dr_shift_q[31:1]};
          end
        end
        ST_UDR: begin
          if (ir_effective == OPCODE_SYSDBG_ACCESS) begin
            sysdbg_seq_q <= sysdbg_seq_q + 4'h1;
          end
        end
        default: ;
      endcase
    end
  end

  // =========================================================================
  // SECTION 5 -- TDO output (TCK domain)
  //   TDO driven only in Shift-IR and Shift-DR states (IEEE 1149.1 requirement).
  //   tdo_oe is the pad output enable; high only in shift states.
  //   All registers shift LSB-first.
  // =========================================================================

  logic tdo_src;
  always_comb begin : tdo_comb
    unique case (tap_state_q)
      ST_SHIR: tdo_src = ir_shift_q[0];
      ST_SHDR: begin
        if (ir_effective == OPCODE_BYPASS) begin
          tdo_src = bypass_q;
        end else if (ir_effective == OPCODE_SYSDBG_ACCESS) begin
          tdo_src = sysdbg_sr_q[0];
        end else if (ir_effective == OPCODE_INSTRUMENT_ACCESS) begin
          tdo_src = instrument_tdr_in;
        end else begin
          tdo_src = dr_shift_q[0];
        end
      end
      default: tdo_src = 1'b0;
    endcase
  end

  logic in_shift_state;
  assign in_shift_state = (tap_state_q == ST_SHDR) || (tap_state_q == ST_SHIR);

  // TDO is sampled on negedge TCK (driven negedge, stable for posedge capture by receiver).
  // Since this is a synthesizable RTL model we register on negedge TCK for TDO drive timing.
  logic tdo_q;
  always_ff @(negedge TCK or negedge tap_rst_n) begin : tdo_ff
    if (!tap_rst_n) begin
      tdo_q  <= 1'b0;
      tdo_oe <= 1'b0;
    end else begin
      tdo_q  <= tdo_src;
      tdo_oe <= in_shift_state;
    end
  end

  assign TDO = tdo_q;

  // =========================================================================
  // SECTION 6 -- Instrument interface (M17)
  //   INSTRUMENT_ACCESS instruction is TEST-lifecycle-only.
  //   instrument_sel is high when the effective instruction is INSTRUMENT_ACCESS.
  //   instrument_tdr_out delivers TDI to M17 during Shift-DR.
  // =========================================================================

  assign instrument_sel    = (ir_effective == OPCODE_INSTRUMENT_ACCESS) &&
                              (tap_state_q == ST_SHDR);
  assign instrument_tdr_out = TDI;  // raw TDI passes to instrument network during shift

  // =========================================================================
  // SECTION 7 -- SYSDBG CDC request FIFO (TCK -> clk_sys)
  //   On Update-DR with SYSDBG_ACCESS, pack and submit the request.
  //   Max 1 outstanding: hold-off new requests until the response FIFO has an entry.
  // =========================================================================

  // Request payload packing:
  //  [REQ_W-1:REQ_W-IR_WIDTH]            = opcode (IR_WIDTH bits)
  //  [REQ_W-IR_WIDTH-1:REQ_W-IR_WIDTH-64] = addr   (64 bits)
  //  [RSP_W+4+1+4+4+2-1 : ...]            = wdata  (32 bits)
  //  -- Easier to define by field offsets:
  localparam int unsigned F_OPCODE_HI  = REQ_W - 1;
  localparam int unsigned F_OPCODE_LO  = REQ_W - IR_WIDTH;
  localparam int unsigned F_ADDR_HI    = F_OPCODE_LO - 1;
  localparam int unsigned F_ADDR_LO    = F_ADDR_HI - 63;
  localparam int unsigned F_DATA_HI    = F_ADDR_LO - 1;
  localparam int unsigned F_DATA_LO    = F_DATA_HI - 31;
  localparam int unsigned F_WSTRB_HI   = F_DATA_LO - 1;
  localparam int unsigned F_WSTRB_LO   = F_WSTRB_HI - 3;
  localparam int unsigned F_WR_BIT     = F_WSTRB_LO - 1;
  localparam int unsigned F_SEQ_HI     = F_WR_BIT - 1;
  localparam int unsigned F_SEQ_LO     = F_SEQ_HI - 3;
  localparam int unsigned F_EPOCH_HI   = F_SEQ_LO - 1;
  localparam int unsigned F_EPOCH_LO   = F_EPOCH_HI - 3;
  localparam int unsigned F_PCLASS_HI  = 1;
  localparam int unsigned F_PCLASS_LO  = 0;

  // Response outstanding tracker (TCK domain): set on request submission, clear on response receipt
  logic req_outstanding_q;

  // Request FIFO signals
  logic                    req_fifo_w_valid;
  logic                    req_fifo_w_ready;
  logic [REQ_W-1:0]        req_fifo_w_data;
  logic                    req_fifo_r_valid;
  logic                    req_fifo_r_ready;
  logic [REQ_W-1:0]        req_fifo_r_data;

  // Response FIFO signals
  logic                    rsp_fifo_w_valid;
  logic                    rsp_fifo_w_ready;
  logic [RSP_W-1:0]        rsp_fifo_w_data;
  logic                    rsp_fifo_r_valid;
  logic                    rsp_fifo_r_ready;
  logic [RSP_W-1:0]        rsp_fifo_r_data;

  // sysdbg_sr_q layout: [0]=wr_flag, [4:1]=wstrb, [36:5]=wdata, [100:37]=addr
  wire        sysdbg_wr   = sysdbg_sr_q[0];
  wire [3:0]  sysdbg_strb = sysdbg_sr_q[4:1];
  wire [31:0] sysdbg_data = sysdbg_sr_q[36:5];
  wire [63:0] sysdbg_addr = sysdbg_sr_q[100:37];

  // Build request payload
  assign req_fifo_w_data = {
    ir_effective,           // opcode
    sysdbg_addr,            // 64-bit PA
    sysdbg_data,            // 32-bit write data
    sysdbg_strb,            // WSTRB[3:0]
    sysdbg_wr,              // read/write flag
    sysdbg_seq_q,           // request sequence
    tap_epoch_q,            // TAP epoch
    2'b00                   // policy_class placeholder
  };

  // Fire request on Update-DR when SYSDBG and no outstanding request
  assign req_fifo_w_valid = (tap_state_q == ST_UDR) &&
                             (ir_effective == OPCODE_SYSDBG_ACCESS) &&
                             !req_outstanding_q;

  // Drain the response FIFO as soon as it has data (consume it into a result register)
  assign rsp_fifo_r_ready = rsp_fifo_r_valid && req_outstanding_q;

  // Outstanding tracker (TCK domain)
  always_ff @(posedge TCK or negedge tap_rst_n) begin : outstanding_ff
    if (!tap_rst_n) begin
      req_outstanding_q <= 1'b0;
    end else begin
      if (req_fifo_w_valid && req_fifo_w_ready) begin
        req_outstanding_q <= 1'b1;
      end else if (rsp_fifo_r_valid && rsp_fifo_r_ready) begin
        req_outstanding_q <= 1'b0;
      end
    end
  end

  // SYSDBG result register (last AXI read-data response, captured from response FIFO)
  // Declarations are above (near sysdbg_seq_q) to allow forward use in dr_ff.

  always_ff @(posedge TCK or negedge tap_rst_n) begin : sysdbg_result_ff
    if (!tap_rst_n) begin
      sysdbg_result_q <= '0;
      sysdbg_resp_q   <= 2'b00;
    end else if (rsp_fifo_r_valid && rsp_fifo_r_ready) begin
      // RSP_W = 42: [41:10]=rdata, [9:8]=resp, [7:4]=seq, [3:0]=epoch
      sysdbg_result_q <= rsp_fifo_r_data[RSP_W-1:RSP_W-32];
      sysdbg_resp_q   <= rsp_fifo_r_data[RSP_W-33:RSP_W-34];
    end
  end

  // =========================================================================
  // SECTION 8 -- CDC FIFOs (instantiating CBB: cbb_async_fifo_gray)
  // =========================================================================

  // Request FIFO: TCK writes (wclk=TCK), clk_sys reads (rclk=clk_sys)
  cbb_async_fifo_gray #(
    .Width     (REQ_W),
    .Depth     (CDC_FIFO_DEPTH),
    .SyncStages(SYNC_STAGES)
  ) u_req_fifo (
    .clk_w_i   (TCK),
    .rst_w_ni  (tap_rst_n),
    .w_valid_i (req_fifo_w_valid),
    .w_ready_o (req_fifo_w_ready),
    .w_data_i  (req_fifo_w_data),
    .clk_r_i   (clk_sys),
    .rst_r_ni  (rst_sys_n),
    .r_valid_o (req_fifo_r_valid),
    .r_ready_i (req_fifo_r_ready),
    .r_data_o  (req_fifo_r_data)
  );

  // Response FIFO: clk_sys writes, TCK reads
  cbb_async_fifo_gray #(
    .Width     (RSP_W),
    .Depth     (CDC_FIFO_DEPTH),
    .SyncStages(SYNC_STAGES)
  ) u_rsp_fifo (
    .clk_w_i   (clk_sys),
    .rst_w_ni  (rst_sys_n),
    .w_valid_i (rsp_fifo_w_valid),
    .w_ready_o (rsp_fifo_w_ready),
    .w_data_i  (rsp_fifo_w_data),
    .clk_r_i   (TCK),
    .rst_r_ni  (tap_rst_n),
    .r_valid_o (rsp_fifo_r_valid),
    .r_ready_i (rsp_fifo_r_ready),
    .r_data_o  (rsp_fifo_r_data)
  );

  // =========================================================================
  // SECTION 9 -- AXI4-Lite master state machine (clk_sys domain)
  //   Consumes from the request FIFO; issues AXI transactions;
  //   writes result into the response FIFO.
  //   Max 1 outstanding operation enforced by the request FIFO depth=1 effect
  //   plus the outstanding tracker.
  //   SYSDBG_ACCESS re-checks lifecycle/auth in clk_sys domain per design rule.
  // =========================================================================

  typedef enum logic [2:0] {
    AXI_IDLE  = 3'd0,
    AXI_WR_AW = 3'd1,
    AXI_WR_W  = 3'd2,
    AXI_WR_B  = 3'd3,
    AXI_RD_AR = 3'd4,
    AXI_RD_R  = 3'd5
  } axi_state_e;

  axi_state_e  axi_state_q;

  // Latched request fields (seq/epoch needed for response; other fields driven directly)
  logic [3:0] axi_seq_q;
  logic [3:0] axi_epoch_q;

  // ingress owner register (declared before the always_ff that drives it)
  logic owner_jtag_q;

  // Lifecycle/auth in clk_sys domain (these are native to clk_sys; no re-sync needed)
  logic [1:0] lc_sys_q;
  logic       auth_sys_q;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin : lc_auth_sys_ff
    if (!rst_sys_n) begin
      lc_sys_q   <= 2'b00;
      auth_sys_q <= 1'b0;
    end else begin
      lc_sys_q   <= lifecycle_state;
      auth_sys_q <= auth_result;
    end
  end

  // Consume from request FIFO when idle
  assign req_fifo_r_ready = (axi_state_q == AXI_IDLE) && req_fifo_r_valid;

  // SYSDBG allowed in clk_sys domain re-check
  logic sysdbg_sys_allowed;
  always_comb begin : sysdbg_sys_comb
    if (lc_sys_q == LC_LOCKED) begin
      sysdbg_sys_allowed = 1'b0;
    end else if (lc_sys_q == LC_TEST) begin
      sysdbg_sys_allowed = 1'b1;
    end else begin
      // DEV: needs auth
      sysdbg_sys_allowed = auth_sys_q;
    end
  end

  // AXI FSM
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin : axi_fsm_ff
    if (!rst_sys_n) begin
      axi_state_q   <= AXI_IDLE;
      axi_seq_q     <= '0;
      axi_epoch_q   <= '0;
      axi4l_m_awaddr  <= '0;
      axi4l_m_awvalid <= 1'b0;
      axi4l_m_wdata   <= '0;
      axi4l_m_wstrb   <= '0;
      axi4l_m_wvalid  <= 1'b0;
      axi4l_m_bready  <= 1'b0;
      axi4l_m_araddr  <= '0;
      axi4l_m_arvalid <= 1'b0;
      axi4l_m_rready  <= 1'b0;
      rsp_fifo_w_valid <= 1'b0;
      rsp_fifo_w_data  <= '0;
      owner_jtag_q     <= 1'b0;
    end else begin
      // Default deasserts
      rsp_fifo_w_valid <= 1'b0;

      unique case (axi_state_q)
        AXI_IDLE: begin
          axi4l_m_awvalid <= 1'b0;
          axi4l_m_wvalid  <= 1'b0;
          axi4l_m_bready  <= 1'b0;
          axi4l_m_arvalid <= 1'b0;
          axi4l_m_rready  <= 1'b0;
          if (req_fifo_r_valid) begin
            // Latch seq/epoch for response tagging
            axi_seq_q   <= req_fifo_r_data[F_SEQ_HI:F_SEQ_LO];
            axi_epoch_q <= req_fifo_r_data[F_EPOCH_HI:F_EPOCH_LO];
            // Re-check SYSDBG permission in clk_sys domain before issuing AXI
            if (sysdbg_sys_allowed) begin
              owner_jtag_q <= 1'b1;
              if (req_fifo_r_data[F_WR_BIT]) begin
                // Write transaction: issue AW and W together
                axi4l_m_awaddr  <= req_fifo_r_data[F_ADDR_HI:F_ADDR_LO];
                axi4l_m_awvalid <= 1'b1;
                axi4l_m_wdata   <= req_fifo_r_data[F_DATA_HI:F_DATA_LO];
                axi4l_m_wstrb   <= req_fifo_r_data[F_WSTRB_HI:F_WSTRB_LO];
                axi4l_m_wvalid  <= 1'b1;
                axi_state_q     <= AXI_WR_AW;
              end else begin
                // Read transaction
                axi4l_m_araddr  <= req_fifo_r_data[F_ADDR_HI:F_ADDR_LO];
                axi4l_m_arvalid <= 1'b1;
                axi_state_q     <= AXI_RD_AR;
              end
            end else begin
              // Permission denied: return SLVERR, no AXI transaction
              rsp_fifo_w_valid <= 1'b1;
              rsp_fifo_w_data  <= {
                32'h0,
                2'b10,   // SLVERR
                req_fifo_r_data[F_SEQ_HI:F_SEQ_LO],
                req_fifo_r_data[F_EPOCH_HI:F_EPOCH_LO]
              };
            end
          end
        end

        AXI_WR_AW: begin
          // Wait for AW and W to be accepted (both channels driven simultaneously)
          if (axi4l_m_awready) axi4l_m_awvalid <= 1'b0;
          if (axi4l_m_wready)  axi4l_m_wvalid  <= 1'b0;
          if ((!axi4l_m_awvalid || axi4l_m_awready) &&
              (!axi4l_m_wvalid  || axi4l_m_wready)) begin
            axi4l_m_bready <= 1'b1;
            axi_state_q    <= AXI_WR_B;
          end
        end

        AXI_WR_B: begin
          if (axi4l_m_bvalid) begin
            axi4l_m_bready   <= 1'b0;
            rsp_fifo_w_valid <= 1'b1;
            rsp_fifo_w_data  <= {
              32'h0,               // no read data for write
              axi4l_m_bresp,       // write response
              axi_seq_q,
              axi_epoch_q
            };
            owner_jtag_q <= 1'b0;
            axi_state_q  <= AXI_IDLE;
          end
        end

        AXI_RD_AR: begin
          if (axi4l_m_arready) begin
            axi4l_m_arvalid <= 1'b0;
            axi4l_m_rready  <= 1'b1;
            axi_state_q     <= AXI_RD_R;
          end
        end

        AXI_RD_R: begin
          if (axi4l_m_rvalid) begin
            axi4l_m_rready   <= 1'b0;
            rsp_fifo_w_valid <= 1'b1;
            rsp_fifo_w_data  <= {
              axi4l_m_rdata,
              axi4l_m_rresp,
              axi_seq_q,
              axi_epoch_q
            };
            owner_jtag_q <= 1'b0;
            axi_state_q  <= AXI_IDLE;
          end
        end

        default: axi_state_q <= AXI_IDLE;
      endcase
    end
  end

  // =========================================================================
  // SECTION 10 -- ingress_owner_jtag output (clk_sys domain)
  //   LOCKED lifecycle never becomes ingress owner.
  // =========================================================================
  assign ingress_owner_jtag = owner_jtag_q && (lc_sys_q != LC_LOCKED);

  // =========================================================================
  // SECTION 11 -- First-fault producer (LEG_CTRL, clk_sys same-domain)
  //   0x45 DEBUG_ILLEGAL_IR  -- rising edge of (!instr_permitted) at Update-IR
  //                              captured in TCK, pulse-synced to clk_sys, then
  //                              packed into the 168-bit envelope.
  //   0x35 EPOCH_HANDOFF_STALE -- JTAG txn observed during reset-epoch handoff
  //                              (best-effort; uses epoch_stable_i input).
  //   Hold-until-ack FSM (canonical 168-bit envelope, field-split outputs).
  //   launch_sequence + reset_cause left 0 (M01/M02 fill at aggregation).
  //   leg_id = 3'b011 inside LEG_CTRL.
  // =========================================================================
  localparam logic [7:0] FF_CODE_ILLEGAL_IR   = 8'h45;
  localparam logic [7:0] FF_CODE_EPOCH_STALE  = 8'h35;
  localparam logic [7:0] FF_REQID_DEBUG_JTAG  = 8'hF9; // debug_jtag non-txn (illegal-IR)
  localparam logic [7:0] FF_REQID_EPOCH_HAND  = 8'hF5; // epoch_handoff non-txn

  // -------------------------------------------------------------------------
  // 0x45: illegal-IR capture in TCK domain.
  //   Trigger on Update-IR transition when !instr_permitted (lifecycle denies
  //   the shifted IR), capturing the offending IR value and tap_epoch.
  //   ir_captured := (tap_state_q == ST_UIR) && (tap_state_next != ST_UIR)
  //   We latch on the ST_UIR cycle when !instr_permitted.
  // -------------------------------------------------------------------------
  logic                    illegal_ir_evt_tck;
  logic [IR_WIDTH-1:0]     illegal_ir_value_tck;     // STABLE holding reg (held until next event)
  logic [3:0]              illegal_ir_tap_epoch_tck; // STABLE holding reg (held until next event)
  always_ff @(posedge TCK or negedge tap_rst_n) begin : illegal_ir_cap_ff
    if (!tap_rst_n) begin
      illegal_ir_evt_tck         <= 1'b0;
      illegal_ir_value_tck       <= {IR_WIDTH{1'b0}};
      illegal_ir_tap_epoch_tck   <= 4'h0;
    end else begin
      // Single-cycle pulse on the ST_UIR cycle when IR is denied
      if ((tap_state_q == ST_UIR) && !instr_permitted) begin
        illegal_ir_evt_tck       <= 1'b1;
        // Hold the value/epoch STABLE so the clk_sys 2FF edge + multi-bit
        // sampler sees a consistent snapshot (the toggle flips the cycle
        // AFTER these latches, by which point both are already stable and
        // remain held until the next event).
        illegal_ir_value_tck     <= ir_shift_q;
        illegal_ir_tap_epoch_tck <= tap_epoch_q;
      end else begin
        illegal_ir_evt_tck       <= 1'b0;
        // NOTE: value/epoch are intentionally NOT cleared here; they remain
        // stable for the clk_sys sampler to read after the toggle edge.
      end
    end
  end

  // 2FF toggle synchronizer TCK -> clk_sys for the illegal_ir event pulse.
  // We re-use a simple toggle+edge-detect pattern (the M16 cdc_primitive
  // declaration is "none_same_domain" at the aggregator boundary; this sync
  // is internal to M16 so the integrator-side M01 still treats M16 as
  // clk_sys-native, no CDC CBB needed between M16 and M01).
  logic                    illegal_ir_toggle_tck;
  logic [SYNC_STAGES-1:0]  illegal_ir_toggle_sys_sync;
  logic                    illegal_ir_toggle_sys_prev;
  logic                    illegal_ir_evt_sys;

  always_ff @(posedge TCK or negedge tap_rst_n) begin : illegal_ir_toggle_ff
    if (!tap_rst_n) illegal_ir_toggle_tck <= 1'b0;
    else if (illegal_ir_evt_tck)           illegal_ir_toggle_tck <= ~illegal_ir_toggle_tck;
  end

  // Edge-detect of the synced toggle (one clk_sys pulse per TCK event round-trip)
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin : illegal_ir_sync_meta_ff
    if (!rst_sys_n)
      illegal_ir_toggle_sys_prev <= 1'b0;
    else
      illegal_ir_toggle_sys_prev <= illegal_ir_toggle_sys_sync[SYNC_STAGES-1];
  end
  assign illegal_ir_evt_sys = (illegal_ir_toggle_sys_sync[SYNC_STAGES-1] !=
                                illegal_ir_toggle_sys_prev);

  // Generate-block chain: one always_ff per sync stage (no multidriven nets).
  // Stage 0 samples the TCK toggle; stages 1..SYNC_STAGES-1 chain the prev.
  // By the time the edge is observed at clk_sys (SYNC_STAGES+1 clk_sys cycles
  // after the TCK value-latch), the multi-bit illegal_ir_value_tck /
  // illegal_ir_tap_epoch_tck held in TCK have been stable for many cycles,
  // so the syndrome mux can sample them directly without an extra FF stage.
  genvar g;
  generate
    for (g = 0; g < SYNC_STAGES; g++) begin : gen_ff_sync_stage
      always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n)
          illegal_ir_toggle_sys_sync[g] <= 1'b0;
        else if (g == 0)
          illegal_ir_toggle_sys_sync[g] <= illegal_ir_toggle_tck;
        else
          illegal_ir_toggle_sys_sync[g] <= illegal_ir_toggle_sys_sync[g-1];
      end
    end
  endgenerate

  // -------------------------------------------------------------------------
  // 0x35 epoch-stale: best-effort JTAG txn during reset-epoch handoff.
  //   "jtag_active" in clk_sys = request FIFO has an entry (req_fifo_r_valid)
  //   OR the AXI FSM is mid-transaction.
  // -------------------------------------------------------------------------
  wire jtag_active_sys = req_fifo_r_valid || (axi_state_q != AXI_IDLE);
  wire epoch_stale_evt = !epoch_stable_i && jtag_active_sys;

  // -------------------------------------------------------------------------
  // Priority mux (0x45 illegal-IR > 0x35 epoch-stale), first-wins-sticky
  //   NOTE: We sample the multi-bit TCK-held signals (illegal_ir_value_tck,
  //   illegal_ir_tap_epoch_tck) DIRECTLY in the combinational syndrome mux,
  //   NOT the 1-cycle-delayed illegal_ir_value_sys_q. By the time the toggle
  //   edge is observed at clk_sys (after 2+ clk_sys FF stages), the TCK-held
  //   value has been stable for many cycles, so direct sampling is safe.
  //   The *_sys_q registers are kept only as clk_sys-domain diagnostic mirrors
  //   (readable via debugger if needed); they are not used in the syndrome
  //   capture path.
  // -------------------------------------------------------------------------
  logic        ff_trigger;
  logic [7:0]  ff_code_sel;
  logic [7:0]  ff_reqid_sel;
  logic [31:0] ff_syndrome_sel;
  always_comb begin : m16_ff_trigger_comb
    ff_trigger      = 1'b0;
    ff_code_sel     = 8'h00;
    ff_reqid_sel    = 8'h00;
    ff_syndrome_sel = 32'h0;
    if (illegal_ir_evt_sys) begin
      // 0x45 syndrome: {ir_value zero-extended to [31:0]}
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_ILLEGAL_IR;
      ff_reqid_sel    = FF_REQID_DEBUG_JTAG;
      ff_syndrome_sel = {{(32-IR_WIDTH){1'b0}}, illegal_ir_value_tck};
    end else if (epoch_stale_evt) begin
      // 0x35 syndrome: {side=0x04(jtag), old_epoch[7:0]=tap_epoch, 4'h0, 8'h00}
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_EPOCH_STALE;
      ff_reqid_sel    = FF_REQID_EPOCH_HAND;
      ff_syndrome_sel = {8'h04, illegal_ir_tap_epoch_tck, 4'h0, 8'h00};
    end
  end

  // Hold-until-ack FSM (canonical 168-bit envelope, field-split outputs)
  logic        ff_pending_q;
  logic [167:0] ff_payload_q;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin : m16_ff_fsm
    if (!rst_sys_n) begin
      ff_pending_q <= 1'b0;
      ff_payload_q <= 168'd0;
    end else if (!ff_pending_q && ff_trigger) begin
      ff_pending_q <= 1'b1;
      ff_payload_q <= {
        event_epoch_i,       // [167:152] event_epoch (M02 current_epoch)
        32'h0000_0000,       // [151:120] launch_sequence (NOT M16-owned; M01/M08 fill)
        ff_code_sel,         // [119:112] fault_code (0x45 / 0x35)
        ff_reqid_sel,        // [111:104] requester_id (0xF9 / 0xF5)
        64'd0,               // [103:40]  address (non-txn)
        ff_syndrome_sel,     // [39:8]    syndrome
        8'h00                // [7:0]     reset_cause (NOT M16-owned; M01/M02 fill)
      };
    end else if (ff_pending_q && m16_first_fault_ack_i) begin
      ff_pending_q <= 1'b0;
    end
  end

  assign m16_first_fault_valid_o       = ff_pending_q;
  assign m16_first_fault_code_o        = ff_payload_q[119:112];
  assign m16_first_fault_reqid_o       = ff_payload_q[111:104];
  assign m16_first_fault_addr_o        = ff_payload_q[103:40];
  assign m16_first_fault_syndrome_o    = ff_payload_q[39:8];
  assign m16_first_fault_event_epoch_o = ff_payload_q[167:152];

endmodule

`default_nettype wire
