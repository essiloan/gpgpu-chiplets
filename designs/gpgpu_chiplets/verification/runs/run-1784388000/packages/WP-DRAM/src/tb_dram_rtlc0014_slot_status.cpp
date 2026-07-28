#include <cstdio>
#include <cstdint>
#include <cstring>
#include "Vm14_m15_dut.h"
#include "Vm14_m15_dut___024root.h"
#include "verilated.h"
static VerilatedContext* g_ctx = nullptr;
static void tick(Vm14_m15_dut* d) {
    d->clk_mem = 1; d->eval(); g_ctx->timeInc(1);
    d->clk_mem = 0; d->eval(); g_ctx->timeInc(1);
}
static void axi_idle(Vm14_m15_dut* d) {
    d->axi_awvalid = 0; d->axi_awaddr = 0; d->axi_awid = 0; d->axi_awlen = 0;
    d->axi_awsize = 6; d->axi_awburst = 1; d->axi_awcache = 0; d->axi_awprot = 0;
    d->axi_wvalid = 0; d->axi_wlast = 0; d->axi_bready = 1;
    d->axi_arvalid = 0; d->axi_araddr = 0; d->axi_arid = 0; d->axi_arlen = 0;
    d->axi_arsize = 6; d->axi_arburst = 1; d->axi_arcache = 0; d->axi_arprot = 0;
    d->axi_rready = 1;
}
template <class T> static void vl_zero(T& w) {
    for (size_t i = 0; i < (sizeof(w)/sizeof(uint32_t)); i++) ((uint32_t*)&w)[i] = 0u;
}
static int count_valid(Vm14_m15_dut* d) {
    int n = 0;
    for (int s = 0; s < 24; s++) {
        if (d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s]) n++;
    }
    return n;
}
int main() {
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem = 0; axi_idle(dut); dut->eval();
    dut->rst_mem_n = 0;
    for (int i = 0; i < 4; i++) tick(dut);
    dut->rst_mem_n = 1; tick(dut);
    for (int i = 0; i < 4300; i++) { tick(dut); if (dut->init_done) break; }
    int aw_accepts = 0, b_handshakes = 0;
    // Fire 24 writes
    for (int i = 0; i < 24; i++) {
        uint8_t id = (uint8_t)(0x10+i);
        uint64_t addr = 0xA0000000ULL + (uint64_t)i*0x100ULL;
        dut->axi_awvalid=1; dut->axi_awaddr=addr; dut->axi_awid=id;
        dut->axi_awlen=0; dut->axi_awsize=6; dut->axi_awburst=1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid=1; dut->axi_wlast=1; dut->axi_bready=1;
        bool aw=false, w=false;
        for (int t=0;t<400;t++) {
            tick(dut);
            if (dut->axi_bvalid && dut->axi_bready) b_handshakes++;
            if (!aw && dut->axi_awready) { dut->axi_awvalid=0; aw=true; aw_accepts++; }
            if (!w && dut->axi_wready) { dut->axi_wvalid=0; dut->axi_wlast=0; w=true; }
            if (aw && w) break;
        }
    }
    axi_idle(dut);
    printf("POST_FIRE: aw=%d bh=%d txn_valid_q_count=%d\n", aw_accepts, b_handshakes, count_valid(dut));
    // Stall bready=0 for 200 cycles
    dut->axi_bready = 0;
    for (int t=0; t<200; t++) tick(dut);
    printf("POST_STALL_200cyc: txn_valid_q_count=%d b_valid_q=%d\n",
           count_valid(dut), (int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q);
    // Release
    dut->axi_bready = 1;
    for (int t=0;t<4000;t++) {
        tick(dut);
        if (dut->axi_bvalid && dut->axi_bready) b_handshakes++;
        if (count_valid(dut) == 0) break;
    }
    printf("POST_DRAIN: txn_valid_q_count=%d bh=%d\n", count_valid(dut), b_handshakes);
    return 0;
}
