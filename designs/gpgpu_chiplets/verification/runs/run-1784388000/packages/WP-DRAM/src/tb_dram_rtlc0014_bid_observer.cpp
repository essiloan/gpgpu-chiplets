// tb_dram_rtlc0014_bid_observer.cpp
// Sensitive directed TB that catches the RTL-C-0013 race by OBSERVING AXI BID/RID correctness.
// Strategy: drive 24 back-to-back writes with DISTINCT IDs while CONTINUOUSLY accepting the next
// AW during the dispatch cycle (the race window). After all 24 B-responses, verify the BID stream
// is a permutation of the AWID stream (no BID lost, no BID duplicated, no wrong BID returned).
// This is the actual protocol-level invariant that RTL-C-0013 broke and RTL-C-0014 fixes.
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <set>
#include <vector>
#include "Vm14_m15_dut.h"
#include "verilated.h"

static VerilatedContext* g_ctx = nullptr;
static int g_errors = 0;
static long g_sim_ns = 0;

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

static int test_bid_stream_correctness() {
    const char* TID = "OBL25_BID_STREAM_PERMUTATION";
    printf("BB_TEST_BEGIN test_id=%s seed=0 candidate=RTL-C-0014 package_id=WP-authorized_dram\n", TID);
    fflush(stdout);
    g_errors = 0;

    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem = 0; axi_idle(dut); dut->eval();

    // Reset
    dut->rst_mem_n = 0;
    for (int i = 0; i < 4; i++) tick(dut);
    dut->rst_mem_n = 1; tick(dut);

    // Wait for init_done
    int done = -1;
    for (int i = 0; i < 4300; i++) { tick(dut); if (dut->init_done) { done = i; break; } }
    if (done < 0) {
        printf("BB_CHECK name=OBL25_init_done status=FAIL count=1\n");
        g_errors++;
        printf("BB_TEST_END verdict=fail errors=%d sim_time_fs=%ld test_id=%s\n",
               g_errors, g_sim_ns*1000000LL, TID);
        dut->final(); delete dut; delete g_ctx; g_ctx=nullptr;
        return g_errors;
    }
    printf("BB_CHECK name=OBL25_init_done status=PASS count=1\n");

    // Phase A: fire 24 writes with DISTINCT ids 0x10..0x27, back-to-back.
    // We DO NOT drain B-responses during fire — that maximizes the alloc-dispatch-retire overlap
    // and forces the RTL-C-0013 race window to be exercised.
    std::vector<uint8_t> driven_awids;
    for (int i = 0; i < 24; i++) {
        uint8_t id = (uint8_t)(0x10 + i);
        uint64_t addr = 0x00000000A0000000ULL + (uint64_t)i * 0x100ULL;
        dut->axi_awvalid = 1;
        dut->axi_awaddr = addr;
        dut->axi_awid = id;
        dut->axi_awlen = 0; dut->axi_awsize = 6; dut->axi_awburst = 1;
        vl_zero(dut->axi_wdata);
        vl_zero(dut->axi_wstrb);
        dut->axi_wvalid = 1; dut->axi_wlast = 1;
        dut->axi_bready = 1;
        bool aw_done = false, w_done = false;
        for (int t = 0; t < 400; t++) {
            tick(dut);
            if (!aw_done && dut->axi_awready) {
                dut->axi_awvalid = 0; aw_done = true;
                driven_awids.push_back(id);
            }
            if (!w_done && dut->axi_wready) {
                dut->axi_wvalid = 0; dut->axi_wlast = 0; w_done = true;
            }
            if (aw_done && w_done) break;
        }
    }
    axi_idle(dut);
    dut->axi_bready = 1;

    // Trace counters
    int tsv_rvalid_pulses = 0;
    int tsv_status_valid_pulses = 0;
    int b_id_q_changes = 0;
    uint8_t prev_b_id_q = 0;

    // Phase B: collect all 24 B-responses, capturing BID of each
    std::vector<uint8_t> observed_bids;
    int idle_run = 0;
    for (int t = 0; t < 8000 && (int)observed_bids.size() < 24; t++) {
        tick(dut);
        if (dut->axi_bvalid && dut->axi_bready) {
            observed_bids.push_back((uint8_t)dut->axi_bid);
            idle_run = 0;
        } else {
            idle_run++;
            if (idle_run > 200) break;
        }
    }

    printf("  [info] OBL25 driven_awids=%zu observed_bids=%zu\n",
           driven_awids.size(), observed_bids.size());

    // Phase C: bid stream must be a permutation of awid stream
    std::set<int> awset(driven_awids.begin(), driven_awids.end());
    std::set<int> bidset(observed_bids.begin(), observed_bids.end());
    bool all_24 = ((int)observed_bids.size() == 24);
    bool permutation = (awset == bidset);
    bool no_extra = (observed_bids.size() <= driven_awids.size());

    printf("BB_CHECK name=OBL25_24_b_responses status=%s count=1\n", all_24 ? "PASS" : "FAIL");
    printf("BB_CHECK name=OBL25_bid_stream_is_permutation status=%s count=1\n", permutation ? "PASS" : "FAIL");
    printf("BB_CHECK name=OBL25_no_extra_b status=%s count=1\n", no_extra ? "PASS" : "FAIL");
    if (!all_24) g_errors++;
    if (!permutation) g_errors++;
    if (!no_extra) g_errors++;

    printf("  [info] OBL25 first 8 observed bids:");
    for (size_t k = 0; k < observed_bids.size() && k < 8; k++) printf(" %02x", observed_bids[k]);
    printf("\n");
    printf("  [info] OBL25 last 8 observed bids:");
    for (size_t k = (observed_bids.size()>8)?observed_bids.size()-8:0; k < observed_bids.size(); k++) printf(" %02x", observed_bids[k]);
    printf("\n");
    if (g_errors) {
        printf("  [debug] driven AWIDs:");
        for (auto v : driven_awids) printf(" %02x", v);
        printf("\n  [debug] observed BIDs:");
        for (auto v : observed_bids) printf(" %02x", v);
        printf("\n");
    }

    dut->final(); delete dut; delete g_ctx; g_ctx = nullptr;
    printf("BB_TEST_END verdict=%s errors=%d sim_time_fs=%ld test_id=%s\n",
           g_errors ? "fail" : "pass", g_errors, g_sim_ns*1000000LL, TID);
    return g_errors;
}

int main(int argc, char** argv) {
    (void)argc; (void)argv;
    printf("=== RTL-C-0014 BID-stream-permutation observer ===\n");
    fflush(stdout);
    int rc = test_bid_stream_correctness();
    if (rc == 0) printf("ALL_TESTS_PASS total_errors=0\n");
    else printf("SOME_TESTS_FAIL total_errors=%d\n", rc);
    printf("VT_RUN_COMPLETE\n");
    printf("exit:%d\n", rc);
    return rc;
}
