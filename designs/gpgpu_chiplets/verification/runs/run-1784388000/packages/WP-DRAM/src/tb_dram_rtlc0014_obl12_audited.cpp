// Audited OBL12: drives the EXACT same stimulus as the canonical directed_harness_v5 OBL12,
// but checks REAL txn_valid_q occupancy via --public-flat-rw. Confirms whether the canonical
// PASS was a false positive.
#include <cstdio>
#include <cstdint>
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
static int count_valid(Vm14_m15_dut* d) {
    int n=0; for(int s=0;s<24;s++) if(d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s]) n++; return n;
}
int main() {
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem=0; axi_idle(dut); dut->eval();
    dut->rst_mem_n=0; for(int i=0;i<4;i++) tick(dut);
    dut->rst_mem_n=1; tick(dut);
    int done=-1;
    for(int i=0;i<4300;i++){tick(dut);if(dut->init_done){done=i;break;}}
    printf("BB_TEST_BEGIN test_id=OBL12_AUDITED seed=0 candidate=RTL-C-0014 package_id=WP-authorized_dram\n");
    int err=0;
    printf("BB_CHECK name=OBL12_init_done status=%s count=1\n", done>=0?"PASS":"FAIL");
    if(done<0) err++;
    // Fire 24 back-to-back writes (canonical OBL12 stimulus)
    int fired=0;
    for(int i=0;i<24;i++) {
        dut->axi_awvalid=1; dut->axi_awaddr=0x0000000010000000ULL+(uint64_t)i*0x1000ULL;
        dut->axi_awid=(uint8_t)(0x10+i);
        dut->axi_awlen=0; dut->axi_awsize=6; dut->axi_awburst=1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid=1; dut->axi_wlast=1; dut->axi_bready=1;
        bool awd=false,wd=false;
        for(int t=0;t<800;t++) {
            tick(dut);
            if(!awd && dut->axi_awready){dut->axi_awvalid=0;awd=true;fired++;}
            if(!wd && dut->axi_wready){dut->axi_wvalid=0;dut->axi_wlast=0;wd=true;}
            if(awd&&wd) break;
        }
    }
    printf("BB_CHECK name=OBL12_24_fired status=%s count=1\n", fired==24?"PASS":"FAIL");
    if(fired!=24) err++;
    axi_idle(dut); dut->axi_bready=1;
    // Drain 8000 cycles
    int bh=0;
    for(int t=0;t<8000;t++) {
        tick(dut);
        if(dut->axi_bvalid && dut->axi_bready) bh++;
    }
    int real_occ = count_valid(dut);
    bool real_fsv = dut->axi_awready || dut->axi_arready;
    printf("BB_CHECK name=OBL12_REAL_occ_zero status=%s count=1\n", real_occ==0?"PASS":"FAIL");
    printf("BB_CHECK name=OBL12_REAL_fsv status=%s count=1\n", real_fsv?"PASS":"FAIL");
    if(real_occ!=0) err++;
    if(!real_fsv) err++;
    printf("  [info] OBL12_AUDITED fired=%d bh=%d REAL_occ=%d REAL_fsv=%d\n",
           fired, bh, real_occ, (int)real_fsv);
    // Per-slot dump if occupied
    if (real_occ) {
        printf("  [debug] occupied slots:");
        for(int s=0;s<24;s++) {
            if(dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s])
                printf(" %d(id=%02x)", s, (int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_id_q[s]);
        }
        printf("\n");
    }
    printf("BB_TEST_END verdict=%s errors=%d test_id=OBL12_AUDITED\n", err?"fail":"pass", err);
    return err;
}
