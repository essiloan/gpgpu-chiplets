// SPDX-License-Identifier: Apache-2.0
//
// M03g bridge_error_mapper — aggregates all error categories into the host-visible
// sticky `BRIDGE_ERROR_STATUS[4:0]` CSR (5 bits, Iter3 widened from 4).
// Implements mas.md §5.7 bridge_error_policy verbatim, replacing retired R-05.
//
// Error sources are one-cycle pulses (rising edge latches sticky bit). Fatal
// behavior (mas.md §5.7): any sticky bit set -> tl_a_ready deasserts within
// 4 core_clk cycles, blocks new tl_a until ALL bits cleared AND LINK_STATE==READY.
//
// `tl_d_param[0]=1` is emitted ONLY as poison / completion-only (release
// source_id slot); it MUST NOT be decoded by GPU as transaction-success.
// The frozen GPU's SinkD does not consume tl_d_param (COV-05 closed).

`default_nettype none

module bridge_error_mapper (
    input  logic       clk,
    input  logic       rst_n,

    // ----- Error source pulses (1-cycle each, any may fire simultaneously) -----
    input  logic       err_decode,         // bit 0
    input  logic       err_timeout,        // bit 1
    input  logic       err_link_error,     // bit 2
    input  logic       err_mem_ecc_fatal,  // bit 3
    input  logic       err_security_fault, // bit 4 (CON-06 closed)

    // ----- Status & control -----
    input  logic [4:0] w1c_clear,          // host CSR write-1-to-clear
    input  logic       link_state_ready,   // block new tl_a until ready
    output logic [4:0] bridge_error_status,// sticky CSR visible to host
    output logic       fatal_block,        // 1 when any sticky bit set (drives tl_a_ready=0 within 4 cyc)
    output logic       irq_bridge_error,   // aggregated IRQ for DECODE/TIMEOUT
    output logic       irq_link_fatal,     // bit 2 maps here
    output logic       irq_mem_ecc,        // bit 3
    output logic       irq_security_fault  // bit 4 (CON-06 closed)
);

    logic [4:0] sticky_q, sticky_d;

    // Sticky with W1C clear; bits set when source fires, clear only on W1C + source inactive
    always_comb begin
        sticky_d = sticky_q;
        if (err_decode)         sticky_d[0] = 1'b1;
        if (err_timeout)        sticky_d[1] = 1'b1;
        if (err_link_error)     sticky_d[2] = 1'b1;
        if (err_mem_ecc_fatal)  sticky_d[3] = 1'b1;
        if (err_security_fault) sticky_d[4] = 1'b1;

        // W1C: clear bits that are written 1 (only if underlying source is currently inactive)
        if (w1c_clear[0] && !err_decode)         sticky_d[0] = 1'b0;
        if (w1c_clear[1] && !err_timeout)        sticky_d[1] = 1'b0;
        if (w1c_clear[2] && !err_link_error)     sticky_d[2] = 1'b0;
        if (w1c_clear[3] && !err_mem_ecc_fatal)  sticky_d[3] = 1'b0;
        if (w1c_clear[4] && !err_security_fault) sticky_d[4] = 1'b0;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) sticky_q <= 5'b0;
        else        sticky_q <= sticky_d;
    end

    assign bridge_error_status = sticky_q;

    // Fatal: blocks new tl_a until ALL sticky cleared AND LINK_STATE==READY
    assign fatal_block          = |sticky_q || !link_state_ready;

    // IRQ mapping (mas.md §5.7 table)
    assign irq_bridge_error    = sticky_q[0] | sticky_q[1];
    assign irq_link_fatal      = sticky_q[2];
    assign irq_mem_ecc         = sticky_q[3];
    assign irq_security_fault  = sticky_q[4];

endmodule

`default_nettype wire
