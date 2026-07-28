// =============================================================================
// tb_wp_dram_pkg.sv
// WP-DRAM testbench support package — marker protocol, types, scoreboard
// Design: gpgpu_chiplets | profile: system-gpgpu-no-uvm (Verilator-primary)
// run_tag: run-1784833792 | rtl_candidate_id: RTL-C-0030 (d-8478cb3714cf2f8552f952ca)
// verif_candidate_id: VER-8fee41319e6f15591622
//
// No UVM (ADR-009). Directed + scoreboard + SVA only. Every checker emits the
// BB_TEST_BEGIN / BB_CHECK / BB_TEST_END marker protocol — never a bare $display
// verdict (evidence-model.md §5). Random tests carry a recorded seed; directed
// tests a stable test_id. Finite watchdog on every test.
// =============================================================================
`default_nettype none
package tb_wp_dram_pkg;

    // -------------------------------------------------------------------------
    // Marker protocol — machine verdict. Any verdict derived from these only.
    // -------------------------------------------------------------------------
    task automatic bb_test_begin(input string test_id,
                                 input string seed,
                                 input string candidate);
        // CRLF-tolerant, single-line, parseable by parse_verilator.py.
        $display("BB_TEST_BEGIN test_id=%0s seed=%0s candidate=%0s",
                 test_id, seed, candidate);
    endtask

    task automatic bb_check(input string name,
                            input string status,   // "PASS" | "FAIL" | "WARN"
                            input integer count,
                            input string detail);
        $display("BB_CHECK name=%0s status=%0s count=%0d detail=%0s",
                 name, status, count, detail);
    endtask

    task automatic bb_test_end(input string verdict,    // "PASS" | "FAIL"
                               input integer errors,
                               input integer warnings,
                               input longint sim_time_fs);
        $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
                 verdict, errors, warnings, sim_time_fs);
        // The run terminates with a finite wall-clock via $finish/$fatal above.
        if (verdict == "PASS") $finish;
        else $fatal(1, "WP-DRAM checker FAIL — see BB_CHECK lines above");
    endtask

    // -------------------------------------------------------------------------
    // Address-map constants (must match M14 decode_dpa).
    //   dpa[3:0]=byte_slice, [6:4]=bank_in_group, [8:7]=layer, [9]=group,
    //   [19:10]=column, [29:20]=row. sys_pa[29:0] = DPA (1 GiB).
    // -------------------------------------------------------------------------
    localparam int unsigned DPA_W       = 30;
    localparam int unsigned ROW_W       = 10;
    localparam int unsigned COL_W       = 10;
    localparam int unsigned LAYER_W     = 2;
    localparam int unsigned NUM_LAYERS  = 4;

    // Reference-model transaction record.
    typedef struct packed {
        bit        valid;
        bit        is_write;   // 1=write, 0=read
        bit [7:0]  axi_id;
        bit [63:0] axi_addr;
        bit [1023:0] wdata;
        bit [127:0]  wstrb;
    } ref_txn_t;

    // Per-AXI-ID expected-write ledger (used for read-back comparison).
    // Keyed on {layer,group,row,col} -> data.
    typedef struct packed {
        bit                 written;
        bit [1:0]           layer;
        bit                 group;
        bit [ROW_W-1:0]     row;
        bit [COL_W-1:0]     col;
        bit [1023:0]        data;
    } mem_cell_t;

    // Decompose a system physical address into the address-map fields.
    function automatic void decode_dpa(input bit [63:0] sys_pa,
                                       output bit [ROW_W-1:0] row,
                                       output bit [COL_W-1:0] col,
                                       output bit [LAYER_W-1:0] layer,
                                       output bit group);
        bit [DPA_W-1:0] dpa;
        dpa   = sys_pa[DPA_W-1:0];
        row   = dpa[29:20];
        col   = dpa[19:10];
        layer = dpa[8:7];
        group = dpa[9];
    endfunction

    // Compose a sys_pa from address-map fields (bijection probe helper).
    function automatic bit [63:0] compose_pa(input bit [ROW_W-1:0] row,
                                             input bit [COL_W-1:0] col,
                                             input bit [LAYER_W-1:0] layer,
                                             input bit group);
        bit [DPA_W-1:0] dpa;
        dpa = '0;
        dpa[29:20] = row;
        dpa[19:10] = col;
        dpa[9]     = group;
        dpa[8:7]   = layer;
        // dpa[6:0] = bank/byte slice — all-zero for the bijection probe (no
        // two distinct {row,col,layer,group} tuples may alias to the same PA).
        return {34'h0, dpa};
    endfunction

endpackage
`default_nettype wire
