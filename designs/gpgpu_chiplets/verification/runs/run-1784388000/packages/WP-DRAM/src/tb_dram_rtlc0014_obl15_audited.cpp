#include <cstdio>
#include <cstdint>
#include "Vm14_m15_dut.h"
#include "Vm14_m15_dut___024root.h"
#include "verilated.h"
static VerilatedContext* g_ctx = nullptr;
static void tick(Vm14_m15_dut* d){d->clk_mem=1;d->eval();g_ctx->timeInc(1);d->clk_mem=0;d->eval();g_ctx->timeInc(1);}
static void axi_idle(Vm14_m15_dut* d){d->axi_awvalid=0;d->axi_awaddr=0;d->axi_awid=0;d->axi_awlen=0;d->axi_awsize=6;d->axi_awburst=1;d->axi_awcache=0;d->axi_awprot=0;d->axi_wvalid=0;d->axi_wlast=0;d->axi_bready=1;d->axi_arvalid=0;d->axi_araddr=0;d->axi_arid=0;d->axi_arlen=0;d->axi_arsize=6;d->axi_arburst=1;d->axi_arcache=0;d->axi_arprot=0;d->axi_rready=1;}
template<class T> static void vl_zero(T&w){for(size_t i=0;i<(sizeof(w)/sizeof(uint32_t));i++)((uint32_t*)&w)[i]=0u;}
static int count_valid(Vm14_m15_dut* d){int n=0;for(int s=0;s<24;s++)if(d->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s])n++;return n;}
int main(){
    g_ctx=new VerilatedContext;auto* dut=new Vm14_m15_dut(g_ctx,"TOP");
    dut->clk_mem=0;axi_idle(dut);dut->eval();
    dut->rst_mem_n=0;for(int i=0;i<4;i++)tick(dut);
    dut->rst_mem_n=1;tick(dut);
    for(int i=0;i<4300;i++){tick(dut);if(dut->init_done)break;}
    printf("BB_TEST_BEGIN test_id=OBL15_AUDITED_8DUP_WRITES seed=0 candidate=RTL-C-0014 package_id=WP-authorized_dram\n");
    int err=0;
    int fired=0;
    for(int i=0;i<8;i++){
        dut->axi_awvalid=1;dut->axi_awaddr=0x50000000ULL+(uint64_t)i*0x1000ULL;dut->axi_awid=0x55;
        dut->axi_awlen=0;dut->axi_awsize=6;dut->axi_awburst=1;
        vl_zero(dut->axi_wdata);vl_zero(dut->axi_wstrb);
        dut->axi_wvalid=1;dut->axi_wlast=1;dut->axi_bready=1;
        bool aw=false,wd=false;
        for(int t=0;t<400;t++){tick(dut);
            if(!aw&&dut->axi_awready){dut->axi_awvalid=0;aw=true;fired++;}
            if(!wd&&dut->axi_wready){dut->axi_wvalid=0;dut->axi_wlast=0;wd=true;}
            if(aw&&wd)break;}
    }
    printf("BB_CHECK name=OBL15_8_dup_fired status=%s count=1\n",fired==8?"PASS":"FAIL");
    if(fired!=8)err++;
    axi_idle(dut);dut->axi_bready=1;
    for(int t=0;t<6000;t++)tick(dut);
    int occ=count_valid(dut);
    printf("BB_CHECK name=OBL15_REAL_occ_zero status=%s count=1\n",occ==0?"PASS":"FAIL");
    if(occ!=0)err++;
    printf("  [info] OBL15_AUDITED fired=%d REAL_occ=%d\n",fired,occ);
    if(occ){printf("  [debug] occupied:");for(int s=0;s<24;s++)if(dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_valid_q[s])printf(" %d(id=%02x)",s,(int)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__txn_id_q[s]);printf("\n");}
    printf("BB_TEST_END verdict=%s errors=%d test_id=OBL15_AUDITED_8DUP_WRITES\n",err?"fail":"pass",err);
    return err;
}
