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
    printf("BB_TEST_BEGIN test_id=OBL13_AUDITED_24READS seed=0 candidate=RTL-C-0014 package_id=WP-authorized_dram\n");
    int err=0;
    printf("BB_CHECK name=OBL13_init_done status=%s count=1\n", done>=0?"PASS":"FAIL");
    if(done<0)err++;
    int fired=0;
    for(int i=0;i<24;i++) {
        dut->axi_arvalid=1; dut->axi_araddr=0x0000000020000000ULL+(uint64_t)i*0x1000ULL;
        dut->axi_arid=(uint8_t)(0x20+i);
        dut->axi_arlen=0; dut->axi_arsize=6; dut->axi_arburst=1; dut->axi_rready=1;
        bool ar=false;
        for(int t=0;t<400;t++) {
            tick(dut);
            if(!ar && dut->axi_arready){dut->axi_arvalid=0;ar=true;fired++;break;}
        }
    }
    printf("BB_CHECK name=OBL13_24_ar_fired status=%s count=1\n", fired==24?"PASS":"FAIL");
    if(fired!=24)err++;
    axi_idle(dut); dut->axi_rready=1;
    for(int t=0;t<8000;t++) tick(dut);
    int real_occ = count_valid(dut);
    printf("BB_CHECK name=OBL13_REAL_occ_zero status=%s count=1\n", real_occ==0?"PASS":"FAIL");
    if(real_occ!=0)err++;
    printf("  [info] OBL13_AUDITED fired=%d REAL_occ=%d\n", fired, real_occ);
    if (real_occ) {
        printf("  [debug] occupied slots:");
        for(int s=0;s<24;s++) {
            if(dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s])
                printf(" %d(id=%02x)", s, (int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_id_q[s]);
        }
        printf("\n");
    }
    printf("BB_TEST_END verdict=%s errors=%d test_id=OBL13_AUDITED_24READS\n", err?"fail":"pass", err);
    return err;
}
