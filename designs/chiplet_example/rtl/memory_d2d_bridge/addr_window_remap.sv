// SPDX-License-Identifier: Apache-2.0
//
// M03c addr_window_remap — translates the GPU's 32b TileLink address into the
// 48b global address space by adding a programmable base. Combinational with
// registered output (per mas.md §5.5 / read_path.md F3 — 1 cycle @ 1 GHz).
//
// Address translation:  addr_global[47:0] = WIN_BASE[47:0] + zero_extend(addr_local[31:0])
//                       (mas.md §2.3 / §5.2, CON-03 fix)
//
// Window-bounds check:  WIN_BASE <= addr_global < (WIN_BASE + WIN_LIMIT) else
//                       raise window_violation (consumed by M03g bridge_error_mapper
//                       as SECURITY_FAULT — mas.md §5.7 bit 4).

`default_nettype none

module addr_window_remap (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [47:0] cfg_win_base,
    input  logic [31:0] cfg_win_limit,

    // Upstream (from M03a tl_a_d_slave)
    input  logic        in_valid,
    input  logic [31:0] in_addr_local,
    input  logic        in_is_mem_op,   // opcode in {Get,PutFull,PutPartial,Arithmetic,Logical}

    // Downstream (to M03d / axi_master)
    output logic        out_valid,
    output logic [47:0] out_addr_global,

    // To M03g bridge_error_mapper
    output logic        window_violation
);

    logic [47:0] addr_global_combined;
    logic [47:0] win_upper_bound;     // WIN_BASE + WIN_LIMIT (saturating)
    logic        out_of_window;

    assign addr_global_combined = cfg_win_base + {16'h0000, in_addr_local};
    assign win_upper_bound      = cfg_win_base + {16'h0000, cfg_win_limit};
    assign out_of_window        = in_is_mem_op &&
                                  ((addr_global_combined < cfg_win_base) ||
                                   (addr_global_combined >= win_upper_bound));

    assign out_valid         = in_valid;
    assign out_addr_global   = addr_global_combined;
    assign window_violation  = out_of_window && in_valid;

endmodule

`default_nettype wire
