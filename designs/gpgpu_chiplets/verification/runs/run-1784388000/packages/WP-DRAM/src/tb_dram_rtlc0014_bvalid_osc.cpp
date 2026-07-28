#include <cstdio>
#include <cstdint>
#include "Vm14_m15_dut.h"
#include "Vm14_m15_dut___024root.h"
#include "verilated.h"
static VerilatedContext* g_ctx = nullptr;
static void tick(Vm14_m15_dut* d) {
    d->clk_mem = 1; d->eval(); g_ctx->timeInc(1);
    d->clk_mem = 0; d->eval(); g_ctx->timeInc(1);
}
static void axi_idle(Vm14_m15_dut* d) {
    d->axi_awvalid=0; d->axi_awaddr=0; d->axi_awid=0; d->axi_awlen=0;
    d->axi_awsize=6; d->axi_awburst=1; d->axi_awcache=0; d->axi_awprot=0;
    d->axi_wvalid=0; d->axi_wlast=0; d->axi_bready=1;
    d->axi_arvalid=0; d->axi_araddr=0; d->axi_arid=0; d->axi_arlen=0;
    d->axi_arsize=6; d->axi_arburst=1; d->axi_arcache=0; d->axi_arprot=0;
    d->axi_rready=1;
}
template <class T> static void vl_zero(T& w) {
    for (size_t i=0;i<(sizeof(w)/sizeof(uint32_t));i++) ((uint32_t*)&w)[i]=0u;
}
int main() {
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem=0; axi_idle(dut); dut->eval();
    dut->rst_mem_n=0; for(int i=0;i<4;i++) tick(dut);
    dut->rst_mem_n=1; tick(dut);
    for(int i=0;i<4300;i++) { tick(dut); if(dut->init_done) break; }
    int aw=0;
    for(int i=0;i<24;i++) {
        dut->axi_awvalid=1; dut->axi_awaddr=0x10000000ULL+(uint64_t)i*0x1000ULL; dut->axi_awid=(uint8_t)(0x10+i);
        dut->axi_awlen=0; dut->axi_awsize=6; dut->axi_awburst=1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid=1; dut->axi_wlast=1; dut->axi_bready=1;
        bool awd=false,wd=false;
        for(int t=0;t<400;t++) {
            tick(dut);
            if(!awd && dut->axi_awready) { dut->axi_awvalid=0; awd=true; aw++; }
            if(!wd && dut->axi_wready) { dut->axi_wvalid=0; dut->axi_wlast=0; wd=true; }
            if(awd && wd) break;
        }
    }
    axi_idle(dut);
    // Dump b_valid_q + slot clear events for 50 cycles after fire
    int prev_bv = 0;
    int b_rising = 0;
    int b_falling = 0;
    int cleared_events = 0;
    int prev_txn_valid[24] = {0};
    for (int s=0;s<24;s++) prev_txn_valid[s] = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s];
    for(int t=0;t<100;t++) {
        tick(dut);
        int bv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q;
        int br = dut->axi_bready;
        if (bv && !prev_bv) b_rising++;
        if (!bv && prev_bv) b_falling++;
        // Detect slot clear events
        for (int s=0;s<24;s++) {
            int tv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s];
            if (prev_txn_valid[s] && !tv) cleared_events++;
            prev_txn_valid[s] = tv;
        }
        // Print every 10 cycles
        if (t<30 || t%10==0) {
            int occ=0; for(int s=0;s<24;s++) if(dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s]) occ++;
            printf("T+%02d bv=%d br=%d bid=%02x occ=%d tsv_rv=%d tsv_rt=%02x b_rslot=%02x\n",
                   t, bv, br, (int)dut->axi_bid, occ,
                   (int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rvalid,
                   (int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rtag,
                   (int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_retire_slot_q);
        }
        prev_bv = bv;
    }
    printf("SUMMARY b_rising=%d b_falling=%d cleared_events=%d\n", b_rising, b_falling, cleared_events);
    return 0;
}
