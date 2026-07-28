// Same as timing_trace, but hold axi_bready=0 for 50 cycles after firing.
// Question: does tsv_rtag advance during the bready=0 stall?
#include <cstdio>
#include <cstdint>
#include <cstring>
#include "Vm14_m15_dut.h"
#include "Vm14_m15_dut___024root.h"
#include "verilated.h"
static VerilatedContext* g_ctx = nullptr;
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
int main() {
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem = 0; axi_idle(dut); dut->eval();
    dut->rst_mem_n = 0;
    for (int i = 0; i < 4; i++) tick(dut);
    dut->rst_mem_n = 1; tick(dut);
    int done = -1;
    for (int i = 0; i < 4300; i++) { tick(dut); if (dut->init_done) { done = i; break; } }
    printf("INIT_DONE_AT:%d\n", done);

    int aw_accepts = 0, b_handshakes = 0;
    int prev_b_valid_q = 0;
    long cyc = 0;
    auto dump = [&](const char* tag) {
        uint8_t tsv_rv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rvalid;
        uint8_t tsv_rt = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rtag;
        uint8_t b_v = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q;
        uint8_t b_rslot = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_retire_slot_q;
        uint8_t lat_slot_at_rt = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__lat_slot_q[tsv_rt];
        printf("CYC:%ld %s tsv_rv=%d tsv_rt=%02x b_v=%d b_rslot=%02x lat_slot[rt]=%02x bid=%02x bready=%d\n",
               cyc, tag, tsv_rv, tsv_rt, b_v, b_rslot, lat_slot_at_rt, (int)dut->axi_bid, (int)dut->axi_bready);
    };

    // Fire 24 writes, NO backpressure (full bready=1) — the b-handshakes fire as retires come.
    for (int i = 0; i < 24; i++) {
        uint8_t id = (uint8_t)(0x10 + i);
        uint64_t addr = 0x00000000A0000000ULL + (uint64_t)i * 0x100ULL;
        dut->axi_awvalid = 1;
        dut->axi_awaddr = addr;
        dut->axi_awid = id;
        dut->axi_awlen = 0; dut->axi_awsize = 6; dut->axi_awburst = 1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid = 1; dut->axi_wlast = 1;
        dut->axi_bready = 1;   // allow B to drain
        bool aw = false, w = false;
        for (int t = 0; t < 400; t++) {
            tick(dut); cyc++;
            int bv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q;
            if (dut->axi_bvalid && dut->axi_bready) {
                if (b_handshakes < 8) dump("B_HANDSHAKE");
                b_handshakes++;
            }
            if (bv && !prev_b_valid_q && b_handshakes < 8) dump("B_VALID_ASSERT");
            prev_b_valid_q = bv;
            if (!aw && dut->axi_awready) { dut->axi_awvalid = 0; aw = true; aw_accepts++; }
            if (!w && dut->axi_wready) { dut->axi_wvalid = 0; dut->axi_wlast = 0; w = true; }
            if (aw && w) break;
        }
    }
    printf("--- after fire: aw_accepts=%d b_handshakes=%d cyc=%ld ---\n", aw_accepts, b_handshakes, cyc);

    // Now apply HEAVY b-backpressure: hold bready=0 for 100 cycles. See if any new b_valid asserts.
    axi_idle(dut);
    dut->axi_bready = 0;
    int b_asserts_during_stall = 0;
    uint8_t tsv_rt_during_stall = 0;
    int distinct_tsv_rt = 0;
    int prev_rv = 0;
    int observed_tsv_rt[256] = {0};
    for (int t = 0; t < 200; t++) {
        tick(dut); cyc++;
        int bv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q;
        int rv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rvalid;
        uint8_t rt = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rtag;
        if (bv && !prev_b_valid_q) {
            b_asserts_during_stall++;
            if (b_asserts_during_stall < 8) dump("B_VALID_DURING_STALL");
        }
        if (rv && !observed_tsv_rt[rt]) { observed_tsv_rt[rt] = 1; distinct_tsv_rt++; }
        prev_b_valid_q = bv;
        prev_rv = rv;
    }
    printf("--- after 200-cyc stall: b_asserts=%d distinct_tsv_rt=%d ---\n",
           b_asserts_during_stall, distinct_tsv_rt);

    // Release and drain
    dut->axi_bready = 1;
    for (int t = 0; t < 8000 && b_handshakes < aw_accepts; t++) {
        tick(dut); cyc++;
        if (dut->axi_bvalid && dut->axi_bready) {
            if (b_handshakes < 8) dump("B_HANDSHAKE_POST");
            b_handshakes++;
        }
    }
    printf("FINAL: aw_accepts=%d b_handshakes=%d\n", aw_accepts, b_handshakes);
    printf("VT_RUN_COMPLETE\n");
    return 0;
}
