// =============================================================================
// test_e2e_cold_boot.sv  —  E2E-COLD-BOOT directed test
// WP-SYS | verif_candidate_id: VER-C-7B25057F1306 | run_tag: run-1784175968
// Requirements: SYS-001 SYS-015 SYS-025 SYS-037
// test_id: E2E-COLD-BOOT-001  (directed; no seed)
//
// Precondition:  DUT in power-on reset (por_n=0, all clocks running)
// Stimulus:      Assert POR for 10 cycles; release; wait for boot_status/activity_state
// Checkpoints:   rst_sys_n deasserts after POR release; all 4 domain resets deassert
//                sequentially per M02 ordering; boot_status reaches READY (0x02)
//                within WATCHDOG_CYCLES
// Oracle:        boot_status[1:0] == 2'b10 (READY) AND activity_state == 3'h1 (ACTIVE)
//                irq must NOT assert spuriously during cold boot
// Postcondition: explicit poll of internal state; NOT just "activity_state != 0"
// Timeout:       50 000 clk_sys cycles (100 µs)
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

program test_e2e_cold_boot;
    // Reference to harness top
    // In Verilator C++ TB we use DPI: declare extern-C function for observe
    // For pure-SV program + module approach we access via hierarchical ref
    // (Verilator -Wall tolerates intra-design hierarchical refs in programs)

    import "DPI-C" context task dpi_bb_test_begin(input string tid,
                                                   input string seed,
                                                   input string cand);
    import "DPI-C" context task dpi_bb_check(input string nm,
                                              input string stat,
                                              input int    cnt,
                                              input string det);
    import "DPI-C" context task dpi_bb_test_end(input string verd,
                                                 input int    errs,
                                                 input int    warns,
                                                 input longint fs);
endprogram
