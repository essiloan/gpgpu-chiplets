// Small deterministic reset sequencer for project-owned wrapper domains.
// Per-domain reset synchronizers remain outside this controller.

`default_nettype none

module cbb_reset_domain_controller #(
  parameter int unsigned NumDomains = 4,
  parameter int unsigned MinAssertCycles = 4,
  parameter int unsigned DrainTimeoutCycles = 16,
  localparam int unsigned HoldCountWidth =
      (MinAssertCycles <= 1) ? 1 : $clog2(MinAssertCycles),
  localparam int unsigned DrainCountWidth =
      (DrainTimeoutCycles <= 1) ? 1 : $clog2(DrainTimeoutCycles)
) (
  input  logic                  clk_ctrl_i,
  input  logic                  rst_ctrl_ni,
  input  logic                  por_ni,
  input  logic [NumDomains-1:0] sw_reset_req_i,
  input  logic [NumDomains-1:0] fault_reset_req_i,
  input  logic [NumDomains-1:0] domain_idle_i,
  input  logic [NumDomains-1:0] clock_ready_i,
  input  logic [NumDomains-1:0] clear_status_i,
  output logic [NumDomains-1:0] reset_req_no,
  output logic [NumDomains-1:0] reset_status_o,
  output logic [NumDomains-1:0] sw_cause_o,
  output logic [NumDomains-1:0] fault_cause_o,
  output logic [NumDomains-1:0] forced_reset_o,
  output logic [NumDomains-1:0] busy_o
);
  typedef enum logic [1:0] {
    StateRun,
    StateDrain,
    StateAsserted
  } reset_state_e;

  reset_state_e state_q [NumDomains];
  logic [HoldCountWidth-1:0] hold_count_q [NumDomains];
  logic [DrainCountWidth-1:0] drain_count_q [NumDomains];
  wire global_reset_ni = rst_ctrl_ni && por_ni;

  initial begin
    assert (NumDomains > 0)
      else $fatal(1, "cbb_reset_domain_controller NumDomains must be positive");
    assert (MinAssertCycles > 0)
      else $fatal(1, "cbb_reset_domain_controller MinAssertCycles must be positive");
    assert (DrainTimeoutCycles > 0)
      else $fatal(1, "cbb_reset_domain_controller DrainTimeoutCycles must be positive");
  end

  for (genvar d = 0; d < NumDomains; d++) begin : gen_outputs
    always_comb begin
      reset_req_no[d] = (state_q[d] != StateAsserted);
      busy_o[d]       = (state_q[d] != StateRun);
    end
  end

  always_ff @(posedge clk_ctrl_i or negedge global_reset_ni) begin
    if (!global_reset_ni) begin
      reset_status_o <= '1;
      sw_cause_o     <= '0;
      fault_cause_o  <= '0;
      forced_reset_o <= '0;
      for (int unsigned d = 0; d < NumDomains; d++) begin
        state_q[d]       <= StateAsserted;
        hold_count_q[d]  <= '0;
        drain_count_q[d] <= '0;
      end
    end else begin
      for (int unsigned d = 0; d < NumDomains; d++) begin
        if (clear_status_i[d]) begin
          reset_status_o[d] <= 1'b0;
          sw_cause_o[d]     <= 1'b0;
          fault_cause_o[d]  <= 1'b0;
          forced_reset_o[d] <= 1'b0;
        end

        unique case (state_q[d])
          StateRun: begin
            hold_count_q[d]  <= '0;
            drain_count_q[d] <= '0;
            if (!clock_ready_i[d]) begin
              state_q[d]       <= StateAsserted;
              reset_status_o[d] <= 1'b1;
              forced_reset_o[d] <= 1'b1;
            end else if (sw_reset_req_i[d] || fault_reset_req_i[d]) begin
              reset_status_o[d] <= 1'b1;
              if (sw_reset_req_i[d]) begin
                sw_cause_o[d] <= 1'b1;
              end
              if (fault_reset_req_i[d]) begin
                fault_cause_o[d] <= 1'b1;
              end
              if (domain_idle_i[d]) begin
                state_q[d] <= StateAsserted;
              end else begin
                state_q[d] <= StateDrain;
              end
            end
          end

          StateDrain: begin
            if (sw_reset_req_i[d]) begin
              sw_cause_o[d] <= 1'b1;
            end
            if (fault_reset_req_i[d]) begin
              fault_cause_o[d] <= 1'b1;
            end

            if (!clock_ready_i[d]) begin
              state_q[d]       <= StateAsserted;
              forced_reset_o[d] <= 1'b1;
            end else if (domain_idle_i[d]) begin
              state_q[d]       <= StateAsserted;
              drain_count_q[d] <= '0;
            end else if (drain_count_q[d] >=
                         DrainCountWidth'(DrainTimeoutCycles - 1)) begin
              state_q[d]       <= StateAsserted;
              drain_count_q[d] <= '0;
              forced_reset_o[d] <= 1'b1;
            end else begin
              drain_count_q[d] <= drain_count_q[d] + 1'b1;
            end
          end

          StateAsserted: begin
            drain_count_q[d] <= '0;
            if (hold_count_q[d] < HoldCountWidth'(MinAssertCycles - 1)) begin
              hold_count_q[d] <= hold_count_q[d] + 1'b1;
            end else if (clock_ready_i[d] &&
                         !sw_reset_req_i[d] && !fault_reset_req_i[d]) begin
              state_q[d]      <= StateRun;
              hold_count_q[d] <= '0;
            end
          end

          default: begin
            state_q[d]       <= StateAsserted;
            hold_count_q[d]  <= '0;
            drain_count_q[d] <= '0;
            reset_status_o[d] <= 1'b1;
            forced_reset_o[d] <= 1'b1;
          end
        endcase
      end
    end
  end
endmodule

`default_nettype wire
