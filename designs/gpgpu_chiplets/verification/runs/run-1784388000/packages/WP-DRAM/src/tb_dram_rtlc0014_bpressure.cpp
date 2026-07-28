// tb_dram_rtlc0014_bpressure.cpp
// Sensitive test for the retire-slot latch (R-C0013-003). Holds BREADY=0 across multiple
// tsv_rvalid pulses (so tsv_rtag advances past the originating retire). Then releases BREADY.
// Under RTL-C-0014 (latched b_retire_slot_q / r_retire_slot_q), each B-response clears its OWN
// slot — all 24 retire correctly, occupancy returns to 0, free_slot_valid re-asserts.
// Under MUT-B (live lat_slot_q[tsv_rtag] at consume), the wrong slot is cleared — leak.
// Under MUT-C (ID-scan with duplicate IDs), multiple slots cleared per B — over-retire.
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <vector>
#include "Vm14_m15_dut.h"
#include "verilated.h"

static VerilatedContext* g_ctx = nullptr;
static int g_errors = 0;
static long g_sim_ns = 0;
static int g_aw_accepts = 0;
static int g_ar_accepts = 0;
static int g_b_consumes = 0;
static int g_r_consumes = 0;

static void tick(Vm14_m15_dut* d) {
    d->clk_mem = 1; d->eval(); g_ctx->timeInc(1);
    d->clk_mem = 0; d->eval(); g_ctx->timeInc(1);
    g_sim_ns += 2;
}
static void axi_idle(Vm14_m15_dut* d) {
    d->axi_awvalid = 0; d->axi_awaddr = 0;
    d->axi_awid = 0; d->axi_awlen = 0;
    d->axi_awsize = 6; d->axi_awburst = 1;
    d->axi_awcache = 0; d->axi_awprot = 0;
    d->axi_wvalid = 0; d->axi_wlast = 0;
    d->axi_bready = 1;
    d->axi_arvalid = 0; d->axi_araddr = 0;
    d->axi_arid = 0; d->axi_arlen = 0;
    d->axi_arsize = 6; d->axi_arburst = 1;
    d->axi_arcache = 0; d->axi_arprot = 0;
    d->axi_rready = 1;
}
template <class T> static void vl_zero(T& w) {
    for (size_t i = 0; i < (sizeof(w)/sizeof(uint32_t)); i++) ((uint32_t*)&w)[i] = 0u;
}
static int count_occ() {
    int w = g_aw_accepts - g_b_consumes; if (w < 0) w = 0;
    int r = g_ar_accepts - g_r_consumes; if (r < 0) r = 0;
    return w + r;
}

static int test_obl26_bpressure_latch() {
    const char* TID = "OBL26_BPRESSURE_LATCH";
    printf("BB_TEST_BEGIN test_id=%s seed=0 candidate=RTL-C-0014 package_id=WP-authorized_dram\n", TID);
    fflush(stdout);
    g_errors = 0;
    g_aw_accepts = g_b_consumes = 0;
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem = 0; axi_idle(dut); dut->eval();
    dut->rst_mem_n = 0;
    for (int i = 0; i < 4; i++) tick(dut);
    dut->rst_mem_n = 1; tick(dut);
    int done = -1;
    for (int i = 0; i < 4300; i++) { tick(dut); if (dut->init_done) { done = i; break; } }
    if (done < 0) {
        printf("BB_CHECK name=OBL26_init_done status=FAIL count=1\n"); g_errors++;
        printf("BB_TEST_END verdict=fail errors=%d test_id=%s\n", g_errors, TID);
        return g_errors;
    }
    printf("BB_CHECK name=OBL26_init_done status=PASS count=1\n");

    // Phase A: fire 24 DISTINCT-id writes, holding bready=1 during fire
    for (int i = 0; i < 24; i++) {
        uint8_t id = (uint8_t)(0x10 + i);
        uint64_t addr = 0x00000000B0000000ULL + (uint64_t)i * 0x80ULL;
        dut->axi_awvalid = 1; dut->axi_awaddr = addr; dut->axi_awid = id;
        dut->axi_awlen = 0; dut->axi_awsize = 6; dut->axi_awburst = 1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid = 1; dut->axi_wlast = 1;
        dut->axi_bready = 1;
        bool aw = false, w = false;
        for (int t = 0; t < 400; t++) {
            tick(dut);
            if (dut->axi_bvalid && dut->axi_bready) g_b_consumes++;
            if (!aw && dut->axi_awready) { dut->axi_awvalid = 0; aw = true; g_aw_accepts++; }
            if (!w && dut->axi_wready) { dut->axi_wvalid = 0; dut->axi_wlast = 0; w = true; }
            if (aw && w) break;
        }
    }
    axi_idle(dut);

    // Phase B: hold bready=0 for 80 cycles — let tsv_rtag advance past all pending retires
    dut->axi_bready = 0;
    for (int i = 0; i < 80; i++) tick(dut);

    // Phase C: release bready, drain all pending B-responses
    dut->axi_bready = 1;
    int idle = 0;
    for (int t = 0; t < 4000; t++) {
        tick(dut);
        if (dut->axi_bvalid && dut->axi_bready) { g_b_consumes++; idle = 0; }
        else idle++;
        if (count_occ() == 0 && idle > 100) break;
    }

    int occ_final = count_occ();
    bool fsv = (dut->axi_awready != 0) || (dut->axi_arready != 0);

    printf("BB_CHECK name=OBL26_all_24_drained status=%s count=1\n", (g_b_consumes == 24) ? "PASS" : "FAIL");
    printf("BB_CHECK name=OBL26_occ_zero status=%s count=1\n", (occ_final == 0) ? "PASS" : "FAIL");
    printf("BB_CHECK name=OBL26_free_slot_valid status=%s count=1\n", fsv ? "PASS" : "FAIL");
    if (g_b_consumes != 24) g_errors++;
    if (occ_final != 0) g_errors++;
    if (!fsv) g_errors++;
    printf("  [info] OBL26 aw_accepts=%d b_consumes=%d occ=%d fsv=%d\n",
           g_aw_accepts, g_b_consumes, occ_final, (int)fsv);

    // Phase D: RE-ACCEPT test — try to fire 1 more write. Under MUT-B, AWREADY will be stuck low
    // because a leaked slot never cleared.
    dut->axi_awvalid = 1; dut->axi_awaddr = 0xC0000000ULL; dut->axi_awid = 0xD0;
    dut->axi_awlen = 0; dut->axi_awsize = 6; dut->axi_awburst = 1;
    vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
    dut->axi_wvalid = 1; dut->axi_wlast = 1;
    dut->axi_bready = 1;
    bool reaccept = false;
    for (int t = 0; t < 200; t++) {
        tick(dut);
        if (dut->axi_awready) { reaccept = true; break; }
    }
    printf("BB_CHECK name=OBL26_reaccept_after_drain status=%s count=1\n", reaccept ? "PASS" : "FAIL");
    if (!reaccept) g_errors++;

    dut->final(); delete dut; delete g_ctx; g_ctx = nullptr;
    printf("BB_TEST_END verdict=%s errors=%d sim_time_fs=%ld test_id=%s\n",
           g_errors ? "fail" : "pass", g_errors, g_sim_ns*1000000LL, TID);
    return g_errors;
}

int main(int argc, char** argv) {
    (void)argc; (void)argv;
    printf("=== RTL-C-0014 B-pressure latch test ===\n"); fflush(stdout);
    int rc = test_obl26_bpressure_latch();
    if (rc == 0) printf("ALL_TESTS_PASS total_errors=0\n");
    else printf("SOME_TESTS_FAIL total_errors=%d\n", rc);
    printf("VT_RUN_COMPLETE\nexit:%d\n", rc);
    return rc;
}
