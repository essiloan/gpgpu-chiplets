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
static void dump_slots(Vm14_m15_dut* d, const char* tag) {
    printf("=== %s ===\n", tag);
    for (int s=0;s<24;s++) {
        int tv = d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s];
        int tw = d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_write_q[s];
        int tid = d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_id_q[s];
        if (tv) printf("  slot %02d: valid=%d write=%d id=%02x\n", s, tv, tw, tid);
    }
    // Dump lat_slot_q[0..30] (non-zero only)
    printf("  lat_slot_q:");
    for (int k=0;k<32;k++) {
        int v = d->rootp->m14_m15_dut__DOT__u_m14__DOT__lat_slot_q[k];
        printf(" [%d]=%d", k, v);
    }
    printf("\n");
    printf("  lat_valid_q:");
    for (int k=0;k<32;k++) {
        int v = d->rootp->m14_m15_dut__DOT__u_m14__DOT__lat_valid_q[k];
        printf(" [%d]=%d", k, v);
    }
    printf("\n");
    printf("  lat_rd_q:");
    for (int k=0;k<32;k++) {
        int v = d->rootp->m14_m15_dut__DOT__u_m14__DOT__lat_rd_q[k];
        printf(" [%d]=%d", k, v);
    }
    printf("\n");
    printf("  lat_tag_q:");
    for (int k=0;k<32;k++) {
        int v = d->rootp->m14_m15_dut__DOT__u_m14__DOT__lat_tag_q[k];
        printf(" [%d]=%02x", k, v);
    }
    printf("\n");
}
int main() {
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem=0; axi_idle(dut); dut->eval();
    dut->rst_mem_n=0; for(int i=0;i<4;i++) tick(dut);
    dut->rst_mem_n=1; tick(dut);
    for(int i=0;i<4300;i++) { tick(dut); if(dut->init_done) break; }
    // Fire 8 writes (smaller for clearer dump)
    int aw=0;
    for(int i=0;i<8;i++) {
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
    dump_slots(dut, "POST_FIRE_8_WRITES");
    axi_idle(dut);
    for (int t=0;t<200;t++) tick(dut);
    dump_slots(dut, "POST_DRAIN_200CYC");
    return 0;
}
