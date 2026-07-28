// Re-run OBL12 with REAL txn_valid_q inspection via --public-flat-rw.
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
    for (size_t i=0; i<(sizeof(w)/sizeof(uint32_t)); i++) ((uint32_t*)&w)[i] = 0u;
}
static int count_valid(Vm14_m15_dut* d) {
    int n=0; for (int s=0;s<24;s++) if (d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s]) n++; return n;
}
static int count_valid_write(Vm14_m15_dut* d) {
    int n=0; for (int s=0;s<24;s++) if (d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s] && d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_write_q[s]) n++; return n;
}
int main() {
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem=0; axi_idle(dut); dut->eval();
    dut->rst_mem_n=0; for (int i=0;i<4;i++) tick(dut);
    dut->rst_mem_n=1; tick(dut);
    for (int i=0;i<4300;i++) { tick(dut); if (dut->init_done) break; }
    int aw=0;
    // Fire 24 back-to-back writes with distinct IDs (canonical OBL12)
    for (int i=0;i<24;i++) {
        dut->axi_awvalid=1; dut->axi_awaddr=0x0000000010000000ULL+(uint64_t)i*0x1000ULL;
        dut->axi_awid=(uint8_t)(0x10+i);
        dut->axi_awlen=0; dut->axi_awsize=6; dut->axi_awburst=1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid=1; dut->axi_wlast=1; dut->axi_bready=1;
        bool awd=false, wd=false;
        for (int t=0;t<400;t++) {
            tick(dut);
            if (!awd && dut->axi_awready) { dut->axi_awvalid=0; awd=true; aw++; }
            if (!wd && dut->axi_wready) { dut->axi_wvalid=0; dut->axi_wlast=0; wd=true; }
            if (awd && wd) break;
        }
    }
    axi_idle(dut);
    printf("BB_TEST_BEGIN test_id=OBL12_REAL_TXNVALID seed=0 candidate=RTL-C-0014 package_id=WP-authorized_dram\n");
    int err = 0;
    printf("BB_CHECK name=OBL12_real_aw_24 status=%s count=1\n", (aw==24?"PASS":"FAIL"));
    if (aw!=24) err++;
    // Drain
    int distinct_b = 0;
    int prev_bvalid = 0;
    int total_bh_cycles = 0;
    for (int t=0;t<6000;t++) {
        tick(dut);
        int bv = dut->axi_bvalid;
        if (bv && !prev_bvalid) distinct_b++;
        if (bv && dut->axi_bready) total_bh_cycles++;
        prev_bvalid = bv;
        if (count_valid(dut) == 0) break;
    }
    int final_occ = count_valid(dut);
    int final_w_occ = count_valid_write(dut);
    printf("BB_CHECK name=OBL12_real_occ_zero status=%s count=1\n", (final_occ==0?"PASS":"FAIL"));
    if (final_occ!=0) err++;
    printf("BB_CHECK name=OBL12_real_distinct_b_24 status=%s count=1\n", (distinct_b>=24?"PASS":"FAIL"));
    if (distinct_b<24) err++;
    printf("  [info] aw=%d distinct_b=%d total_bh_cycles=%d final_occ=%d final_w_occ=%d\n",
           aw, distinct_b, total_bh_cycles, final_occ, final_w_occ);
    printf("BB_TEST_END verdict=%s errors=%d test_id=OBL12_REAL_TXNVALID\n", err?"fail":"pass", err);
    return err;
}
