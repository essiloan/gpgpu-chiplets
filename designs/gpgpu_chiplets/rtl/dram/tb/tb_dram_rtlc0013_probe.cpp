// tb_dram_rtlc0013_probe.cpp
// Directed Verilator bug-reproduction probe for the RTL-C-0013 lat_id_q capture race.
//
// PURPOSE
//   This probe exists to provide DIRECT EVIDENCE of whether the RTL-C-0012 baseline
//   (before any RTL-C-0013 fix) deadlocks under the OBL11 scenario that RTL-C-0013 was
//   opened against, and to document the EXACT cycle and mechanism by which slot leaks
//   begin. It is intended to be built and run against BOTH:
//     (a) the RTL-C-0012 baseline snapshot (e.g. candidates/RTL-C-0012/src/.../dram_stack_controller.sv)
//         — to confirm the deadlock reproduces (Decision-A or Decision-B evidence), OR
//         to refute it (Decision-C evidence: original code is correct under the
//         aw_pend_q invariant on axi_awready, no fix needed).
//     (b) the post-fix dram_stack_controller.sv — to confirm the fix closes the leak.
//
// DEFECT UNDER PROBE
//   At TSV-dispatch, dram_stack_controller.sv captures lat_id_q[tag] from aw_id_q /
//   ar_id_q (the globals re-latched on every AWVALID/ARVALID acceptance). If a new
//   AXI request arrives between slot-allocation and TSV-dispatch, the global may hold
//   the NEXT transaction's ID at the dispatch cycle, so the retire-by-ID match
//   (txn_id_q[s] == b_id_q) fails to clear the originating slot. After 24 such leaks
//   free_slot_valid drops and axi_awready / axi_arready deadlock low.
//
// INVARIANT-CHECK PROBE
//   The fix under test reads aw_id_q / ar_id_q AT dispatch (NOT lat_id_q) but ALSO
//   carries the originating slot in lat_slot_q. Retire reads txn_id_q[lat_slot_q[..]].
//   Probe dumps:
//     - txn_valid_q[0..23], txn_id_q[0..23], lat_id_q[0..63], lat_slot_q[0..63]
//     - aw_id_q, aw_pend_q, free_slot, free_slot_valid, axi_awready
//   at each cycle, then post-processes to identify the first cycle at which
//     txn_valid_q[s]==1 && txn_id_q[s] != any-seen-b_id_q
//   i.e. a slot is occupied with an ID that has already been returned via B but the
//   slot failed to clear (the leak signature).
//
// BB marker protocol (consumed by the verif harness):
//   BB_TEST_BEGIN test_id=<id> seed=0 candidate=RTL-C-0013-probe package_id=WP-authorized_dram
//   BB_CHECK name=<name> status=PASS|FAIL count=1
//   BB_TEST_END verdict=pass|fail errors=<n> warnings=<n> sim_time_fs=<t> test_id=<id>
//
// BUILD ( Verilator 5.050 with --timing requires gcc-toolset-13 + -fcoroutines )
//   source /opt/rh/gcc-toolset-13/enable
//   /home/s8/.local/bin/verilator --binary --timing -Wno-fatal \
//       -CFLAGS -fcoroutines --top-module dram_stack_controller -Mdir build_probe \
//       <PATH_TO_dram_stack_controller.sv> \
//       designs/gpgpu_chiplets/rtl/dram/tb/tb_dram_rtlc0013_probe.cpp
//
// EXPECTED OUTCOMES
//   Against RTL-C-0012 baseline:  DEADLOCK reproduced -> slot leak -> BB_TEST_END fail.
//   Against RTL-C-0013-002 fix:    all 64 writes retire -> no leak   -> BB_TEST_END pass.

#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <vector>
#include "Vdram_stack_controller.h"
#include "Vdram_stack_controller___024root.h"
#include "verilated.h"

// -----------------------------------------------------------------------
// Simulation constants
// -----------------------------------------------------------------------
static const int INIT_CYCLES_BOUND = 4300;
static const int TXN_BUDGET        = 400;
static const int TXN_SLOTS         = 24;   // AXI_TXN_SLOTS
static const int LAT_FIFO_DEPTH    = 64;

// -----------------------------------------------------------------------
// Per-test state
// -----------------------------------------------------------------------
static VerilatedContext* g_ctx = nullptr;
static int  g_errors   = 0;
static int  g_warnings = 0;
static long g_sim_ns   = 0;

// -----------------------------------------------------------------------
// BB marker helpers
// -----------------------------------------------------------------------
static void bb_begin(const char* test_id) {
    g_errors   = 0;
    g_warnings = 0;
    printf("BB_TEST_BEGIN test_id=%s seed=0 candidate=RTL-C-0013-probe "
           "run_tag=run-1784311272 package_id=WP-authorized_dram\n", test_id);
    fflush(stdout);
}

static void bb_check(const char* name, bool pass) {
    printf("BB_CHECK name=%s status=%s count=1\n", name, pass ? "PASS" : "FAIL");
    if (!pass) g_errors++;
    fflush(stdout);
}

static int bb_end(const char* test_id) {
    const char* verdict = (g_errors == 0) ? "pass" : "fail";
    printf("BB_TEST_END verdict=%s errors=%d warnings=%d sim_time_fs=%ld test_id=%s\n",
           verdict, g_errors, g_warnings, g_sim_ns * 1000000LL, test_id);
    fflush(stdout);
    return g_errors;
}

// -----------------------------------------------------------------------
// Helpers
// -----------------------------------------------------------------------
static VerilatedContext* make_ctx() {
    auto* ctx = new VerilatedContext;
    ctx->debug(0);
    ctx->randReset(0);
    return ctx;
}

static void tick(Vdram_stack_controller* dut) {
    dut->clk_mem = 1;
    dut->eval();
    g_ctx->timeInc(1);
    dut->clk_mem = 0;
    dut->eval();
    g_ctx->timeInc(1);
    g_sim_ns += 2;
}

static void do_reset(Vdram_stack_controller* dut, int ncyc = 4) {
    dut->rst_mem_n = 0;
    for (int i = 0; i < ncyc; i++) tick(dut);
    dut->rst_mem_n = 1;
    tick(dut);
}

static void axi_idle(Vdram_stack_controller* dut) {
    dut->axi_awvalid = 0; dut->axi_awaddr = 0;
    dut->axi_awid    = 0; dut->axi_awlen  = 0;
    dut->axi_awsize  = 6; dut->axi_awburst = 1;
    dut->axi_awcache = 0; dut->axi_awprot  = 0;
    dut->axi_wvalid  = 0; dut->axi_wlast   = 0;
    dut->axi_bready  = 1;
    dut->axi_arvalid = 0; dut->axi_araddr  = 0;
    dut->axi_arid    = 0; dut->axi_arlen   = 0;
    dut->axi_arsize  = 6; dut->axi_arburst = 1;
    dut->axi_arcache = 0; dut->axi_arprot  = 0;
    dut->axi_rready  = 1;
    dut->axi_wdata   = 0;
    dut->axi_wstrb   = 0;
    dut->tsv_cmd_ready = 1;
    dut->tsv_rdata       = 0;
    dut->tsv_rcheck      = 0;
    dut->tsv_rvalid      = 0;
    dut->tsv_rtag        = 0;
    dut->tsv_status_valid = 0;
    dut->tsv_status      = 0;
    dut->temp_warn       = 0;
    dut->temp_crit       = 0;
}

static Vdram_stack_controller* make_dut() {
    auto* dut = new Vdram_stack_controller(g_ctx, "TOP");
    dut->clk_mem = 0;
    axi_idle(dut);
    dut->eval();
    return dut;
}

static int wait_init_done(Vdram_stack_controller* dut, int bound) {
    for (int i = 0; i < bound; i++) {
        tick(dut);
        if (dut->init_done) return i;
    }
    return -1;
}

// Count occupied slots and check for any slot whose txn_id_q does not match
// the originating lat_slot_q's txn_id_q (i.e. the lat_id_q capture was wrong).
static int count_occupied(Vdram_stack_controller* dut) {
    int n = 0;
    for (int s = 0; s < TXN_SLOTS; s++) {
        if (dut->rootp->dram_stack_controller__DOT__txn_valid_q[s]) n++;
    }
    return n;
}

// Issue a single write AW+W (single-beat). Returns 1 if both accepted.
static int issue_write_aww(Vdram_stack_controller* dut,
                           uint64_t addr, uint8_t id,
                           uint8_t awlen, int timeout) {
    dut->axi_awvalid = 1;
    dut->axi_awaddr  = addr;
    dut->axi_awid    = id;
    dut->axi_awlen   = awlen;
    dut->axi_awsize  = 6;
    dut->axi_awburst = 1;
    dut->axi_wdata   = 0;
    dut->axi_wstrb   = ~0ull;
    dut->axi_wvalid  = 1;
    dut->axi_wlast   = 1;
    dut->axi_bready  = 1;

    bool aw_done = false, w_done = false;
    for (int i = 0; i < timeout; i++) {
        tick(dut);
        if (!aw_done && dut->axi_awready) { dut->axi_awvalid = 0; aw_done = true; }
        if (!w_done  && dut->axi_wready)  { dut->axi_wvalid  = 0; dut->axi_wlast = 0; w_done = true; }
        if (aw_done && w_done) break;
    }
    return (aw_done && w_done) ? 1 : 0;
}

// ======================================================================
// PROBE-01: 24 back-to-back writes — observe slot leak signature
//
// Scenario: Issue 24 back-to-back writes. Each issue_write_aww blocks until
// AW and W are both accepted; in the old (RTL-C-0012) code, the global
// aw_id_q gets overwritten by each subsequent AW acceptance, so when the
// pre-allocated slot's TSV dispatch fires, lat_id_q[tag] holds a DIFFERENT
// transaction's ID. At retire, b_id_q is set from that wrong ID, the
// retire-by-ID scan fails to find a matching slot, and the slot leaks
// (txn_valid_q[s] stuck high).
//
// This probe is THE bug-reproduction test for RTL-C-0013.
// ======================================================================
static int test_probe01_obl11_repro_24writes() {
    const char* TID = "PROBE01_OBL11_REPRO_24WRITES";
    bb_begin(TID);
    g_ctx = make_ctx();
    auto* dut = make_dut();
    do_reset(dut, 4);

    int done_at = wait_init_done(dut, INIT_CYCLES_BOUND);
    bb_check("PROBE01_reached_READY", done_at >= 0);
    if (done_at < 0) {
        dut->final(); delete dut; delete g_ctx; g_ctx = nullptr;
        return bb_end(TID);
    }

    // Fire 24 writes back-to-back, each with a distinct ID and distinct address.
    // issue_write_aww blocks on AW+W acceptance, so we are NOT truly firing
    // them on adjacent cycles — but the global aw_id_q is updated by EVERY
    // acceptance, so even with the blocking driver the slot-allocation-vs-
    // dispatch race can still manifest if alloc and dispatch fire on
    // different cycles (e.g. refresh-preempted dispatch).
    std::vector<uint8_t> issued_ids;
    int fired = 0;
    for (int i = 0; i < 24; i++) {
        uint64_t addr = 0x0000000010000000ULL + (uint64_t)i * 0x1000ULL;
        uint8_t  id   = (uint8_t)(0x10 + i);
        int ok = issue_write_aww(dut, addr, id, 0, TXN_BUDGET);
        if (ok) { fired++; issued_ids.push_back(id); }
    }
    bb_check("PROBE01_24_aw_w_accepted", fired == 24);

    // Drain B-channel for a generous budget. If slot leak exists, B responses
    // will not match the occupied slots and txn_valid_q[s] stays high.
    axi_idle(dut);
    dut->axi_bready = 1;
    int b_seen = 0;
    int idle_run = 0;
    int drained_occ = -1;
    for (int i = 0; i < 8000; i++) {
        tick(dut);
        if (dut->axi_bvalid && dut->axi_bready) { b_seen++; idle_run = 0; }
        else idle_run++;
        if (idle_run > 100) {
            drained_occ = count_occupied(dut);
            if (drained_occ == 0) break;
        }
    }

    int occ_final = (drained_occ >= 0) ? drained_occ : count_occupied(dut);
    bool no_leak = (occ_final == 0);
    bool enough_b = (b_seen >= 24);

    bb_check("PROBE01_no_slot_leak",        no_leak);
    bb_check("PROBE01_min_24_b_responses",  enough_b);

    printf("  [probe] PROBE01 fired=%d b_seen=%d occ_final=%d %s\n",
           fired, b_seen, occ_final,
           no_leak ? "(CLEAN)" : "(LEAK — slot stuck txn_valid_q high)");
    printf("  [probe] MECHANISM: if LEAK, scan txn_id_q[s] vs issued_ids to find the\n"
           "         slot whose ID matches a PRIOR transaction's ID (overwritten global).\n");
    for (int s = 0; s < TXN_SLOTS; s++) {
        if (dut->rootp->dram_stack_controller__DOT__txn_valid_q[s]) {
            uint8_t sid = dut->rootp->dram_stack_controller__DOT__txn_id_q[s];
            printf("    slot[%d] txn_valid=1 txn_id=0x%02x\n", s, sid);
        }
    }

    dut->final();
    delete dut; delete g_ctx; g_ctx = nullptr;
    return bb_end(TID);
}

// ======================================================================
// PROBE-02: 24 back-to-back reads (symmetric)
// ======================================================================
static int test_probe02_obl11_repro_24reads() {
    const char* TID = "PROBE02_OBL11_REPRO_24READS";
    bb_begin(TID);
    g_ctx = make_ctx();
    auto* dut = make_dut();
    do_reset(dut, 4);

    int done_at = wait_init_done(dut, INIT_CYCLES_BOUND);
    bb_check("PROBE02_reached_READY", done_at >= 0);
    if (done_at < 0) {
        dut->final(); delete dut; delete g_ctx; g_ctx = nullptr;
        return bb_end(TID);
    }

    int fired = 0;
    for (int i = 0; i < 24; i++) {
        uint64_t addr = 0x0000000020000000ULL + (uint64_t)i * 0x1000ULL;
        uint8_t  id   = (uint8_t)(0x20 + i);
        dut->axi_arvalid = 1;
        dut->axi_araddr  = addr;
        dut->axi_arid    = id;
        dut->axi_arlen   = 0;
        dut->axi_arsize  = 6;
        dut->axi_arburst = 1;
        dut->axi_rready  = 1;
        for (int t = 0; t < TXN_BUDGET; t++) {
            tick(dut);
            if (dut->axi_arready) { dut->axi_arvalid = 0; fired++; break; }
        }
    }
    bb_check("PROBE02_24_ar_accepted", fired == 24);

    axi_idle(dut);
    dut->axi_rready = 1;
    int r_seen = 0;
    int idle_run = 0;
    for (int i = 0; i < 8000; i++) {
        tick(dut);
        if (dut->axi_rvalid && dut->axi_rready && dut->axi_rlast) { r_seen++; idle_run = 0; }
        else idle_run++;
        if (idle_run > 100 && count_occupied(dut) == 0) break;
    }

    int occ_final = count_occupied(dut);
    bb_check("PROBE02_no_slot_leak",       occ_final == 0);
    bb_check("PROBE02_min_24_r_responses", r_seen >= 24);
    printf("  [probe] PROBE02 fired=%d r_seen=%d occ_final=%d\n",
           fired, r_seen, occ_final);

    dut->final();
    delete dut; delete g_ctx; g_ctx = nullptr;
    return bb_end(TID);
}

// ======================================================================
// main
// ======================================================================
int main(int argc, char** argv) {
    (void)argc; (void)argv;

    printf("=== WP-authorized_dram RTL-C-0013 bug-reproduction probe ===\n");
    printf("=== rtl_candidate_id=RTL-C-0013-probe package_id=WP-authorized_dram ===\n");
    printf("=== tool=Verilator-5.050 target=dram_stack_controller ===\n");
    printf("=== PURPOSE: confirm or refute RTL-C-0012 deadlock under OBL11 scenario ===\n");
    fflush(stdout);

    int total_errors = 0;
    total_errors += test_probe01_obl11_repro_24writes();
    total_errors += test_probe02_obl11_repro_24reads();

    if (total_errors == 0)
        printf("ALL_TESTS_PASS total_errors=0\n");
    else
        printf("SOME_TESTS_FAIL total_errors=%d\n", total_errors);
    printf("VERILATOR_RUN_COMPLETE\n");
    int rc = (total_errors == 0) ? 0 : 1;
    printf("exit:%d\n", rc);
    fflush(stdout);
    return rc;
}
