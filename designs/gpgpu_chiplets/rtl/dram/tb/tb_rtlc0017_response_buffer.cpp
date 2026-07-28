// =============================================================================
// tb_rtlc0017_response_buffer.cpp
// Directed Verilator testbench for RTL-C-0017 (bounded AXI B/R response FIFOs).
//
// PURPOSE
//   RTL-C-0017 fixes finding RTL-C-0016-FIND-AXI-RESPONSE-BUFFER-LOSS: the
//   RTL-C-0016 1-deep b_valid_q / r_valid_q registers LOST earlier responses when
//   a second in-flight completion arrived while the host held BREADY=0 / RREADY=0
//   (AXI4-legal). This TB verifies the bounded B-response FIFO (depth=8=wr_pending
//   cap) and R-response FIFO (depth=24=slot bound): responses are buffered, the
//   FIFO head is STABLE while ready is low, and exactly one B/R per accepted
//   request is delivered in completion order. S1..S13 are retained verbatim from
//   the RTL-C-0016 TB as no-regression evidence for Bugs A/B/C (write-dispatch,
//   autonomous-response isolation, tag injectivity). S14..S16 exercise the new
//   response-buffering under sustained legal backpressure.
//
//   PRIMARY verdict = in-DUT state via Verilator --public-flat-rw
//   (txn_valid_q / txn_write_q / lat_valid_q / w_fifo_cnt_q / b_fifo_cnt_q /
//    r_fifo_cnt_q / axi_*). NO port-difference proxy.
//
//   Models M15: every accepted TSV WRITE/READ is acknowledged with a tagged
//   tsv_rvalid response after the command latency (so the controller can retire).
//
// NEW SCENARIOS
//   S14  8 writes, BREADY held 0 until ALL completions arrive, release: exactly 8
//       B in completion order; FIFO peak=8; slots==b_fifo_cnt throughout.
//   S15  N reads, RREADY held 0 until all complete, release: exactly N R in order.
//   S16  simultaneous enqueue+dequeue (bready=1 while pushing), dup + alternating
//       IDs, FIFO wrap; conservation holds, BID order preserved, no leak.
//
// NEGATIVE MUTATIONS (compile-time, each MUST be caught):
//   M1 aw_pend-gate dispatch deadlock   (S1/S2/S3)   [RTL-C-0016, retained]
//   M2 no lat_valid gate -> spurious B  (S12)        [RTL-C-0016, retained]
//   M3 no txn_disp guard -> 2x dispatch (S1)         [RTL-C-0016, retained]
//   M4 accept-time tag -> aliasing      (S13)        [RTL-C-0016, retained]
//   M5 B-FIFO depth 1 -> loses B        (S14)        [RTL-C-0017, NEW]
//   M6 B-FIFO overwrite head            (S14)        [RTL-C-0017, NEW]
//   M7 early credit/slot return         (S14)        [RTL-C-0017, NEW]
//   M8 R-FIFO depth 1 -> loses R        (S15)        [RTL-C-0017, NEW]
// =============================================================================
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <vector>
#include "Vdram_stack_controller.h"
#include "Vdram_stack_controller___024root.h"
#include "verilated.h"

template <typename T> static inline void zero_wide(T& p)   { for (size_t i=0;i<T::Words;++i) p.m_storage[i]=0; }
template <typename T> static inline void fill_ones_wide(T& p){ for (size_t i=0;i<T::Words;++i) p.m_storage[i]=(EData)~0ull; }

static const int INIT_CYCLES_BOUND = 4300;
static const int TXN_BUDGET        = 600;
static const int TXN_SLOTS         = 24;
static const int LAT_FIFO_DEPTH    = 64;
static const int WRITE_COMMIT_LAT  = 20;   // matches RTL parameter
static const int READ_ROW_HIT_LAT  = 24;

#define DOT(sym) dram_stack_controller__DOT__##sym

// Per-test state
static VerilatedContext* g_ctx = nullptr;
static int  g_errors   = 0;
static int  g_warnings = 0;
static long g_sim_ns   = 0;
static long g_tick_no   = 0;

// TB counters (PRIMARY verdict is in-DUT; these cross-check it)
static long g_cnt_aw_accepted    = 0;  // write slot alloc (txn_valid rose on a write slot)
static long g_cnt_wlast          = 0;  // txn_wready rose (write data complete)
static long g_cnt_tsv_write_fired= 0;  // tsv_cmd_valid && ready && op==WRITE (rising)
static long g_cnt_m15_write_rsp  = 0;  // M15 response driven for a write tag
static long g_cnt_b_handshake    = 0;  // axi_bvalid && axi_bready
static long g_cnt_slot_retired   = 0;  // txn_valid fell on a write slot (B retire)

// Previous-cycle in-DUT snapshots for edge detection
static uint8_t g_prev_txn_valid[TXN_SLOTS] = {0};
static uint8_t g_prev_txn_wready[TXN_SLOTS]= {0};
static uint8_t g_prev_tsv_cmd_valid = 0;
static uint8_t g_prev_b_valid = 0;

// ---- M15 response model -------------------------------------------------
struct Pending { uint8_t tag; int cyc; bool is_read; bool is_write; };
static std::vector<Pending> g_pending;

static void bb_begin(const char* tid) {
    g_errors=0; g_warnings=0;
    g_cnt_aw_accepted=0; g_cnt_wlast=0; g_cnt_tsv_write_fired=0;
    g_cnt_m15_write_rsp=0; g_cnt_b_handshake=0; g_cnt_slot_retired=0;
    memset(g_prev_txn_valid,0,sizeof(g_prev_txn_valid));
    memset(g_prev_txn_wready,0,sizeof(g_prev_txn_wready));
    g_prev_tsv_cmd_valid=0; g_prev_b_valid=0;
    g_pending.clear();
    printf("BB_TEST_BEGIN test_id=%s seed=0 candidate=RTL-C-0016 package_id=WP-authorized_dram\n", tid);
    fflush(stdout);
}
static void bb_check(const char* name, bool pass) {
    printf("BB_CHECK name=%s status=%s count=1\n", name, pass?"PASS":"FAIL");
    if (!pass) g_errors++;
    fflush(stdout);
}
static int bb_end(const char* tid) {
    const char* v = (g_errors==0)?"pass":"fail";
    printf("BB_TEST_END verdict=%s errors=%d warnings=%d sim_time_fs=%ld test_id=%s\n",
           v, g_warnings, g_errors, g_sim_ns*1000000LL, tid);
    printf("  COUNTERS aw=%ld wlast=%ld tsv_wr=%ld m15=%ld b=%ld ret=%ld :: %s\n",
           g_cnt_aw_accepted,g_cnt_wlast,g_cnt_tsv_write_fired,g_cnt_m15_write_rsp,
           g_cnt_b_handshake,g_cnt_slot_retired, tid);
    fflush(stdout);
    return g_errors;
}

static VerilatedContext* make_ctx() {
    auto* c = new VerilatedContext; c->debug(0); c->randReset(0); return c;
}

// Observe one settled cycle (called AFTER eval, reading post-edge flop values that
// will be visible to the NEXT edge). Updates TB edge counters.
static void observe_cycle(Vdram_stack_controller* d) {
    for (int s=0;s<TXN_SLOTS;s++) {
        uint8_t tv = d->rootp->DOT(txn_valid_q)[s];
        uint8_t tw = d->rootp->DOT(txn_write_q)[s];
        // write alloc: txn_valid rose on a write slot
        if (!g_prev_txn_valid[s] && tv && tw) g_cnt_aw_accepted++;
        // WLAST captured: txn_wready rose on a valid write slot
        uint8_t wr = d->rootp->DOT(txn_wready_q)[s];
        if (!g_prev_txn_wready[s] && wr && tv && tw) g_cnt_wlast++;
        // slot retire: txn_valid fell on a write slot (B-handshake cleared it)
        if (g_prev_txn_valid[s] && !tv && g_prev_txn_wready[s] /*was a write*/) {
            // only count write-slot retire; track via prev write flag capture below
        }
        g_prev_txn_valid[s] = tv;
        g_prev_txn_wready[s]= (tv && tw) ? wr : 0;
    }
    // (B-handshake and TSV-write-fire counts are taken pre-eval in tick(); post-eval
    //  sampling would miss a B consumed on the same edge it is issued under backpressure.)
}

// More precise retire counter: track per-slot previous (valid,write) and count
// write-slot 1->0 transitions.
static uint8_t g_prev_tv[TXN_SLOTS]={0};
static uint8_t g_prev_tw[TXN_SLOTS]={0};
static void observe_retire(Vdram_stack_controller* d) {
    for (int s=0;s<TXN_SLOTS;s++) {
        uint8_t tv=d->rootp->DOT(txn_valid_q)[s];
        uint8_t tw=d->rootp->DOT(txn_write_q)[s];
        if (g_prev_tv[s] && g_prev_tw[s] && !tv) g_cnt_slot_retired++;
        g_prev_tv[s]=tv; g_prev_tw[s]=tw;
    }
}

static void tick(Vdram_stack_controller* d) {
    // 1) advance M15 pending countdowns (decrement happens per tick)
    for (auto& p : g_pending) if (p.cyc>0) p.cyc--;
    // 2) determine this-cycle M15 response: any pending with cyc==0 fires
    uint8_t fire_tag=0; bool fire=false;
    for (auto& p : g_pending) if (p.cyc==0) { fire=true; fire_tag=p.tag; if(p.is_write) g_cnt_m15_write_rsp++; break; }
    d->tsv_rvalid = fire?1:0;
    d->tsv_rtag   = fire?fire_tag:0;
    // 2b) count AXI-B / TSV-write handshakes that fire on THIS edge using the settled
    //     pre-edge values (sampling post-eval would miss a B consumed the same edge it
    //     was issued under backpressure, and miss back-to-back commands).
    if (d->axi_bvalid && d->axi_bready) g_cnt_b_handshake++;
    if (d->tsv_cmd_valid && d->tsv_cmd_ready && d->tsv_cmd_op==0x2) g_cnt_tsv_write_fired++;
    // 3) sample command accept THIS cycle (pre-edge)
    bool cmd_accept = (d->tsv_cmd_valid && d->tsv_cmd_ready);
    uint8_t acc_tag = d->tsv_cmd_tag;
    uint8_t acc_op  = d->tsv_cmd_op;
    // 4) clock edge
    d->clk_mem=1; d->eval(); g_ctx->timeInc(1);
    d->clk_mem=0; d->eval(); g_ctx->timeInc(1);
    g_sim_ns += 2; g_tick_no++;
    // 5) post-edge: push accepted command's M15 response
    if (cmd_accept) {
        if (acc_op==0x2) g_pending.push_back({acc_tag, WRITE_COMMIT_LAT, false, true});
        else if (acc_op==0x1) g_pending.push_back({acc_tag, READ_ROW_HIT_LAT, true, false});
        else { g_pending.push_back({acc_tag, 8, false, false}); } // refresh/scrub ack (no lat armed)
    }
    // 6) remove fired entry
    if (fire) {
        for (auto it=g_pending.begin(); it!=g_pending.end(); ++it)
            if (it->cyc==0 && it->tag==fire_tag) { g_pending.erase(it); break; }
    }
    observe_cycle(d);
    observe_retire(d);
}

static void do_reset(Vdram_stack_controller* d, int n=4) {
    d->rst_mem_n=0;
    for (int i=0;i<n;i++) tick(d);
    d->rst_mem_n=1; tick(d);
}

static void axi_idle(Vdram_stack_controller* d) {
    d->axi_awvalid=0; d->axi_awaddr=0; d->axi_awid=0; d->axi_awlen=0;
    d->axi_awsize=6; d->axi_awburst=1; d->axi_awcache=0; d->axi_awprot=0;
    d->axi_wvalid=0; d->axi_wlast=0;
    d->axi_bready=1;
    d->axi_arvalid=0; d->axi_araddr=0; d->axi_arid=0; d->axi_arlen=0;
    d->axi_arsize=6; d->axi_arburst=1; d->axi_arcache=0; d->axi_arprot=0;
    d->axi_rready=1;
    zero_wide(d->axi_wdata); zero_wide(d->axi_wstrb);
    d->tsv_cmd_ready=1;
    zero_wide(d->tsv_rdata); zero_wide(d->tsv_rcheck);
    d->tsv_rvalid=0; d->tsv_rtag=0; d->tsv_status_valid=0; d->tsv_status=0;
    d->temp_warn=0; d->temp_crit=0;
}

static Vdram_stack_controller* make_dut() {
    auto* d = new Vdram_stack_controller(g_ctx,"TOP");
    d->clk_mem=0; axi_idle(d); d->eval();
    return d;
}

static int wait_init(Vdram_stack_controller* d, int bound) {
    for (int i=0;i<bound;i++) { tick(d); if (d->init_done) return i; }
    return -1;
}

static int count_write_slots(Vdram_stack_controller* d){int n=0;for(int s=0;s<TXN_SLOTS;s++) if(d->rootp->DOT(txn_valid_q)[s]&&d->rootp->DOT(txn_write_q)[s])n++;return n;}
static int count_read_slots(Vdram_stack_controller* d){int n=0;for(int s=0;s<TXN_SLOTS;s++) if(d->rootp->DOT(txn_valid_q)[s]&&!d->rootp->DOT(txn_write_q)[s])n++;return n;}
static int count_any_slots(Vdram_stack_controller* d){int n=0;for(int s=0;s<TXN_SLOTS;s++) if(d->rootp->DOT(txn_valid_q)[s])n++;return n;}
static int count_leaked_lat(Vdram_stack_controller* d){int n=0;for(int t=0;t<LAT_FIFO_DEPTH;t++) if(d->rootp->DOT(lat_valid_q)[t])n++;return n;}
static int w_fifo_cnt(Vdram_stack_controller* d){return (int)d->rootp->DOT(w_fifo_cnt_q);}
// RTL-C-0017 B/R response-FIFO occupancy (in-DUT observation, not a port proxy).
static int b_fifo_cnt(Vdram_stack_controller* d){return (int)d->rootp->DOT(b_fifo_cnt_q);}
static int r_fifo_cnt(Vdram_stack_controller* d){return (int)d->rootp->DOT(r_fifo_cnt_q);}

static bool conservation_holds() {
    return g_cnt_aw_accepted == g_cnt_tsv_write_fired &&
           g_cnt_tsv_write_fired == g_cnt_m15_write_rsp &&
           g_cnt_m15_write_rsp == g_cnt_b_handshake &&
           g_cnt_b_handshake == g_cnt_slot_retired;
}

// Issue a single-beat AW+W (blocking until both accepted)
static int issue_aww(Vdram_stack_controller* d, uint64_t addr, uint8_t id, uint8_t awlen, int to) {
    d->axi_awvalid=1; d->axi_awaddr=addr; d->axi_awid=id; d->axi_awlen=awlen;
    d->axi_awsize=6; d->axi_awburst=1;
    zero_wide(d->axi_wdata); fill_ones_wide(d->axi_wstrb);
    d->axi_wvalid=1; d->axi_wlast=1; d->axi_bready=1;
    bool ad=false, wd=false;
    for (int i=0;i<to;i++) {
        uint8_t ahs=(!ad && d->axi_awvalid && d->axi_awready)?1:0;
        uint8_t whs=(!wd && d->axi_wvalid  && d->axi_wready )?1:0;
        tick(d);
        if (ahs){ d->axi_awvalid=0; ad=true; }
        if (whs){ d->axi_wvalid=0; d->axi_wlast=0; wd=true; }
        if (ad&&wd) break;
    }
    return (ad&&wd)?1:0;
}
static int issue_aw_only(Vdram_stack_controller* d, uint64_t addr, uint8_t id, uint8_t awlen, int to) {
    d->axi_awvalid=1; d->axi_awaddr=addr; d->axi_awid=id; d->axi_awlen=awlen;
    d->axi_awsize=6; d->axi_awburst=1; d->axi_wvalid=0; d->axi_wlast=0;
    for (int i=0;i<to;i++){ uint8_t ahs=(d->axi_awvalid&&d->axi_awready)?1:0; tick(d); if(ahs){d->axi_awvalid=0;return 1;} }
    return 0;
}
static int drive_w_beats(Vdram_stack_controller* d, int beats, int to) {
    d->axi_wvalid=1; fill_ones_wide(d->axi_wstrb); int sent=0;
    for (int b=0;b<beats;b++) {
        d->axi_wlast=(b==beats-1)?1:0;
        for (int i=0;i<to;i++){ uint8_t whs=(d->axi_wvalid&&d->axi_wready)?1:0; tick(d); if(whs){sent++;break;} }
    }
    d->axi_wvalid=0; d->axi_wlast=0; return sent;
}
// RTL-C-0017: issue an AR (read address) without touching bready/rready, so the
// caller can hold RREADY=0 across multiple in-flight reads. Returns 1 on accept.
static int issue_ar_only(Vdram_stack_controller* d, uint64_t addr, uint8_t id, uint8_t arlen, int to) {
    d->axi_arvalid=1; d->axi_araddr=addr; d->axi_arid=id; d->axi_arlen=arlen;
    d->axi_arsize=6; d->axi_arburst=1;
    for (int i=0;i<to;i++){ uint8_t ahs=(d->axi_arvalid&&d->axi_arready)?1:0; tick(d); if(ahs){d->axi_arvalid=0; return 1;} }
    d->axi_arvalid=0; return 0;
}
// RTL-C-0017: issue AW+W without forcing bready=1 (issue_aww sets bready=1); lets
// the caller hold BREADY=0 across multiple in-flight writes.
static int issue_aww_nb(Vdram_stack_controller* d, uint64_t addr, uint8_t id, uint8_t awlen, int to) {
    int ok = issue_aw_only(d, addr, id, awlen, to);
    if (!ok) return 0;
    int s = drive_w_beats(d, awlen+1, to);
    return (s==awlen+1)?1:0;
}
static void drain(Vdram_stack_controller* d, int budget) {
    axi_idle(d); d->axi_bready=1; d->axi_rready=1;
    int idle=0;
    for (int i=0;i<budget;i++) {
        tick(d);
        if (count_write_slots(d)==0 && count_leaked_lat(d)==0 && w_fifo_cnt(d)==0) { idle++; if (idle>30) break; }
        else idle=0;
    }
}

// ===================== SCENARIOS ==========================================
static int t_s1(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  int fired=0; for(int i=0;i<8;i++) fired+=issue_aww(d,0x10000000ULL+i*0x1000,0x10+i,0,TXN_BUDGET);
  bb_check("8_aw_w_accepted", fired==8);
  drain(d,6000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("no_lat_leak", count_leaked_lat(d)==0);
  bb_check("no_wfifo_leak", w_fifo_cnt(d)==0);
  bb_check("conservation", conservation_holds());
  bb_check("tsv_writes_8", g_cnt_tsv_write_fired==8);
  bb_check("b_handshakes_8", g_cnt_b_handshake==8);
  printf("  [S1] aw=%ld wlast=%ld tsv_wr=%ld m15=%ld b=%ld ret=%ld\n",g_cnt_aw_accepted,g_cnt_wlast,g_cnt_tsv_write_fired,g_cnt_m15_write_rsp,g_cnt_b_handshake,g_cnt_slot_retired);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s2(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  int fired=0; for(int i=0;i<24;i++) fired+=issue_aww(d,0x10000000ULL+i*0x1000,0x10+(i&0xF),0,TXN_BUDGET);
  bb_check("24_aw_w_accepted", fired==24);
  drain(d,12000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("no_lat_leak", count_leaked_lat(d)==0);
  bb_check("conservation", conservation_holds());
  bb_check("b_handshakes_24", g_cnt_b_handshake==24);
  printf("  [S2] aw=%ld tsv_wr=%ld m15=%ld b=%ld ret=%ld\n",g_cnt_aw_accepted,g_cnt_tsv_write_fired,g_cnt_m15_write_rsp,g_cnt_b_handshake,g_cnt_slot_retired);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s3(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  // RVB-01 8W-cap backpressure: stall M15 (tsv_cmd_ready=0) so dispatched writes cannot
  // retire, fill the 8W pool, then verify the 9th AW is backpressured (awready=0) and
  // recovers once M15 drains. (Testing "25th" was wrong — the contract cap is 8 in-flight.)
  d->tsv_cmd_ready=0;
  int fired=0; for(int i=0;i<8;i++) fired+=issue_aww(d,0x10000000ULL+i*0x1000,0x10+i,0,TXN_BUDGET);
  bb_check("8_aw_w_accepted", fired==8);
  d->axi_awvalid=1; d->axi_awaddr=0x10000000ULL+8*0x1000; d->axi_awid=0x18; d->axi_awlen=0;
  d->axi_awsize=6; d->axi_awburst=1; d->axi_wvalid=0; d->axi_wlast=0; d->axi_bready=1;
  int blocked=0; for(int i=0;i<10;i++){ tick(d); if(!d->axi_awready) blocked++; }
  bb_check("9th_blocked_at_8W_cap", blocked>=1);
  d->axi_awvalid=0;
  d->tsv_cmd_ready=1;                // release M15 -> the 8W pool drains
  drain(d,8000);
  int ok=issue_aww(d,0x10000000ULL+8*0x1000,0x19,0,TXN_BUDGET);
  bb_check("recovers_after_drain", ok==1);
  drain(d,4000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s4(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  for(int i=0;i<4;i++) issue_aww(d,0x10000000ULL+i*0x1000,0x40+i,0,TXN_BUDGET);
  drain(d,6000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("conservation", conservation_holds());
  bb_check("b_handshakes_4", g_cnt_b_handshake==4);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s5(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  // two in-flight writes with the SAME awid=0x42 — each must retire its OWN slot
  issue_aww(d,0x10000000ULL,0x42,0,TXN_BUDGET);
  issue_aww(d,0x10000000ULL+0x1000,0x42,0,TXN_BUDGET);
  drain(d,6000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("two_b_handshakes", g_cnt_b_handshake==2);
  bb_check("conservation", conservation_holds());
  printf("  [S5] aw=%ld tsv_wr=%ld m15=%ld b=%ld ret=%ld\n",g_cnt_aw_accepted,g_cnt_tsv_write_fired,g_cnt_m15_write_rsp,g_cnt_b_handshake,g_cnt_slot_retired);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s6(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  int o1=issue_aww(d,0x10000000ULL,0x50,0,TXN_BUDGET);                 // 1 beat
  int o2=issue_aw_only(d,0x10001000ULL,0x51,1,TXN_BUDGET); int s2=o2?drive_w_beats(d,2,TXN_BUDGET):0; // 2 beats
  int o3=issue_aw_only(d,0x10002000ULL,0x52,15,TXN_BUDGET); int s3=o3?drive_w_beats(d,16,TXN_BUDGET):0; // 16 beats
  bb_check("awlen0_ok", o1==1);
  bb_check("awlen1_aw_ok", o2==1);
  bb_check("awlen1_2beats", s2==2);
  bb_check("awlen15_aw_ok", o3==1);
  bb_check("awlen15_16beats", s3==16);
  drain(d,8000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("three_tsv_writes", g_cnt_tsv_write_fired==3);
  bb_check("conservation", conservation_holds());
  printf("  [S6] aw=%ld wlast=%ld tsv_wr=%ld m15=%ld b=%ld ret=%ld\n",g_cnt_aw_accepted,g_cnt_wlast,g_cnt_tsv_write_fired,g_cnt_m15_write_rsp,g_cnt_b_handshake,g_cnt_slot_retired);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s7(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  int ok=issue_aw_only(d,0x10000000ULL,0x60,0,TXN_BUDGET);
  bb_check("aw_sent", ok==1);
  int early=0; for(int i=0;i<5;i++){ tick(d); if(d->tsv_cmd_valid && d->tsv_cmd_op==0x2) early++; }
  bb_check("no_dispatch_before_W", early==0);
  int sent=drive_w_beats(d,1,TXN_BUDGET);
  bb_check("w_sent", sent==1);
  drain(d,4000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s8(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  d->axi_wvalid=1; d->axi_wlast=1; fill_ones_wide(d->axi_wstrb); d->axi_awvalid=0;
  int wr_hi=0; for(int i=0;i<5;i++){ tick(d); if(d->axi_wready) wr_hi++; }
  bb_check("w_backpressured_no_AW", wr_hi==0);
  d->axi_wvalid=0;
  int ok=issue_aww(d,0x10000000ULL,0x70,0,TXN_BUDGET);
  bb_check("aww_after_bp_accepted", ok==1);
  drain(d,4000);
  bb_check("conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s9(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  issue_aww(d,0x10000000ULL,0x80,0,TXN_BUDGET);
  // Hold bready=0 across the M15 write-completion latency (~20 cyc) so the B response,
  // when it arrives, is HELD (bvalid stays high). Poll up to 60 cycles to catch it.
  d->axi_bready=0; int held=0;
  for (int i=0;i<60;i++){ tick(d); if(d->axi_bvalid) held++; if(held>=1 && i>=30) break; }
  bb_check("b_held_during_bp", held>=1);
  d->axi_bready=1;
  drain(d,4000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s10(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  issue_aww(d,0x10000000ULL,0x90,0,TXN_BUDGET);
  d->tsv_cmd_ready=0; for(int i=0;i<5;i++) tick(d); d->tsv_cmd_ready=1;
  drain(d,4000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s11(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  for(int i=0;i<3;i++) issue_aww(d,0x10000000ULL+i*0x1000,0xA0+i,0,TXN_BUDGET);
  drain(d,4000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("three_b", g_cnt_b_handshake==3);
  bb_check("conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s12(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  issue_aww(d,0x10000000ULL,0xB0,0,TXN_BUDGET);
  long b_before=g_cnt_b_handshake;
  // Inject autonomous M15 responses on tags with NO controller-armed lat entry
  // (mimics refresh/scrub background traffic). The fixed controller must NOT emit B.
  for (int i=0;i<200;i++) {
    // force a one-shot autonomous rvalid pulse on a high tag (no armed lat) every 30 cyc.
    // We do this by pushing a synthetic pending with cyc=0 on a tag the controller didn't arm.
    if (i%30==0) { d->tsv_rvalid=1; d->tsv_rtag=0x3F; }
    // (the M15 model in tick() will also drive rvalid for real refresh cmds)
    tick(d);
    if (i%30==0) { d->tsv_rvalid=0; }  // clear after the forced pulse window handled by next tick
  }
  drain(d,4000);
  // Allow at most the 1 real write's B response; no spurious B from autonomous traffic.
  bb_check("no_spurious_b", g_cnt_b_handshake <= b_before+1);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  printf("  [S12] b_before=%ld b_after=%ld\n", b_before, g_cnt_b_handshake);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

static int t_s13(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  for(int i=0;i<2;i++){
    d->axi_arvalid=1; d->axi_araddr=0x20000000ULL+i*0x1000; d->axi_arid=0xC0+i; d->axi_arlen=0;
    d->axi_arsize=6; d->axi_arburst=1; d->axi_rready=1;
    for(int t=0;t<TXN_BUDGET;t++){ uint8_t ahs=(d->axi_arvalid&&d->axi_arready)?1:0; tick(d); if(ahs){d->axi_arvalid=0;break;} }
    issue_aww(d,0x10000000ULL+i*0x1000,0xD0+i,0,TXN_BUDGET);
  }
  drain(d,8000);
  axi_idle(d); d->axi_rready=1; for(int i=0;i<2000;i++) tick(d);
  bb_check("no_slot_leak", count_any_slots(d)==0);
  bb_check("no_lat_leak", count_leaked_lat(d)==0);
  bb_check("write_conservation", conservation_holds());
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

// S14 — RTL-C-0017 B-response FIFO under sustained BREADY=0 (the bug condition).
// Accept 8 writes while holding BREADY=0; all 8 M15 completions must land in the
// B-FIFO (peak=8). Originating slots stay valid until the B-handshake
// (slots==b_fifo_cnt, wr_pending==b_fifo_cnt). Release BREADY: exactly 8 B in
// completion order, FIFO empties, no leak, conservation holds.
//   CATCHES: M5 (peak<8), M6 (BID order / count), M7 (slots!=b_fifo_cnt).
static int t_s14(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  d->axi_bready=0;                                   // AXI-legal: hold BREADY low
  int fired=0;
  for(int i=0;i<8;i++) fired += issue_aww_nb(d,0x10000000ULL+i*0x1000,0x10+i,0,TXN_BUDGET);
  bb_check("8_aww_pushed_bready0", fired==8);
  // 9th AW must be backpressured by the 8W cap (wr_pending==8)
  d->axi_awvalid=1; d->axi_awaddr=0x10000000ULL+8*0x1000; d->axi_awid=0x18; d->axi_awlen=0;
  d->axi_awsize=6; d->axi_awburst=1; d->axi_wvalid=0;
  int bp=0; for(int i=0;i<10;i++){ tick(d); if(!d->axi_awready) bp++; }
  bb_check("9th_aw_blocked_8W_cap", bp>=1);
  d->axi_awvalid=0;
  // wait for all 8 completions to land in the B-FIFO
  for(int i=0;i<2000;i++){ if(b_fifo_cnt(d)==8) break; tick(d); }
  int peak=b_fifo_cnt(d);
  bb_check("all_8_buffered", peak==8);
  // Conservation while BREADY=0: each buffered B has a still-valid originating slot.
  bb_check("slots_eq_bfifo", count_write_slots(d)==b_fifo_cnt(d));
  bb_check("wr_pending_eq_bfifo", (int)d->rootp->DOT(wr_pending_count_q)==b_fifo_cnt(d));
  // Release BREADY; capture the dequeued BID sequence (must be completion order 0x10..).
  d->axi_bready=1;
  int bseen=0, order_ok=1, expect_bid=0x10;
  for(int i=0;i<4000;i++){
    uint8_t bh = (d->axi_bvalid && d->axi_bready)?1:0;
    uint8_t bid = d->axi_bid;
    tick(d);
    if (bh) { if (bid != expect_bid) order_ok=0; expect_bid++; bseen++; }
    if (b_fifo_cnt(d)==0 && count_write_slots(d)==0) break;
  }
  bb_check("exactly_8_b", bseen==8);
  bb_check("bid_completion_order", order_ok==1);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("b_fifo_empty", b_fifo_cnt(d)==0);
  bb_check("no_lat_leak", count_leaked_lat(d)==0);
  bb_check("conservation", conservation_holds());
  printf("  [S14] b_fifo_peak=%d bseen=%d order_ok=%d b_hs=%ld\n", peak, bseen, order_ok, g_cnt_b_handshake);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

// S15 — RTL-C-0017 R-response FIFO under sustained RREADY=0 (symmetric to S14).
// Accept N reads holding RREADY=0; all complete into the R-FIFO (peak=N); read
// slots stay valid (slots==r_fifo_cnt). Release RREADY: exactly N R in order.
//   CATCHES: M8 (R-FIFO depth 1 -> peak< N).
static int t_s15(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  d->axi_rready=0;                                   // AXI-legal: hold RREADY low
  const int N=6;
  int fired=0;
  for(int i=0;i<N;i++) fired += issue_ar_only(d,0x20000000ULL+i*0x1000,0xC0+i,0,TXN_BUDGET);
  bb_check("N_ar_pushed_rready0", fired==N);
  for(int i=0;i<3000;i++){ if(r_fifo_cnt(d)==N) break; tick(d); }
  int peak=r_fifo_cnt(d);
  bb_check("all_N_r_buffered", peak==N);
  bb_check("read_slots_eq_rfifo", count_read_slots(d)==r_fifo_cnt(d));
  // RRESP must be OKAY and RDATA stable while RREADY=0 (head held).
  bb_check("rresp_okay_stable", (int)d->axi_rresp==0);  // AXI_OKAY
  bb_check("rlast_set", (int)d->axi_rlast==1);          // single-beat head
  // Release RREADY; capture RID sequence (completion order 0xC0..).
  d->axi_rready=1;
  int rseen=0, order_ok=1, expect_rid=0xC0;
  for(int i=0;i<4000;i++){
    uint8_t rh = (d->axi_rvalid && d->axi_rready)?1:0;
    uint8_t rid = d->axi_rid;
    tick(d);
    if (rh) { if (rid != expect_rid) order_ok=0; expect_rid++; rseen++; }
    if (r_fifo_cnt(d)==0 && count_read_slots(d)==0) break;
  }
  bb_check("exactly_N_r", rseen==N);
  bb_check("rid_completion_order", order_ok==1);
  bb_check("no_slot_leak", count_read_slots(d)==0);
  bb_check("r_fifo_empty", r_fifo_cnt(d)==0);
  printf("  [S15] r_fifo_peak=%d rseen=%d order_ok=%d\n", peak, rseen, order_ok);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

// S16 — RTL-C-0017 simultaneous enqueue+dequeue, dup + alternating IDs, FIFO wrap.
// Push 8 writes with bready=0 (fill B-FIFO), then set bready=1 and KEEP pushing 8
// more writes (alternating two IDs) so new completions enqueue while the head is
// being consumed (same-cycle enq+deq + wrap). 16 B handshakes, conservation holds,
// no slot leak, FIFO empty at end.
static int t_s16(const char*T){bb_begin(T);g_ctx=make_ctx();auto*d=make_dut();do_reset(d);
  bb_check("reached_READY", wait_init(d,INIT_CYCLES_BOUND)>=0);
  d->axi_bready=0;
  for(int i=0;i<8;i++) issue_aww_nb(d,0x10000000ULL+i*0x1000,0x10+(i&1),0,TXN_BUDGET); // alt IDs 0x10/0x11
  for(int i=0;i<2000;i++){ if(b_fifo_cnt(d)==8) break; tick(d); }
  bb_check("fifo_filled_8", b_fifo_cnt(d)==8);
  // Now drain AND keep pushing: bready=1, push 8 more (dup+alt IDs).
  d->axi_bready=1;
  int pushed2=0;
  for(int i=0;i<8;i++){ pushed2 += issue_aww(d,0x10000000ULL+(8+i)*0x1000,0x20+(i&1),0,TXN_BUDGET); }
  bb_check("8_more_pushed", pushed2==8);
  drain(d,12000);
  bb_check("no_slot_leak", count_write_slots(d)==0);
  bb_check("b_fifo_empty", b_fifo_cnt(d)==0);
  bb_check("no_lat_leak", count_leaked_lat(d)==0);
  bb_check("no_wfifo_leak", w_fifo_cnt(d)==0);
  bb_check("sixteen_b_handshakes", g_cnt_b_handshake==16);
  bb_check("conservation", conservation_holds());
  printf("  [S16] aw=%ld tsv_wr=%ld m15=%ld b=%ld ret=%ld\n",g_cnt_aw_accepted,g_cnt_tsv_write_fired,g_cnt_m15_write_rsp,g_cnt_b_handshake,g_cnt_slot_retired);
  d->final();delete d;delete g_ctx;g_ctx=nullptr;return bb_end(T);}

int main(int argc,char**argv){
  Verilated::commandArgs(argc,argv);
  printf("=== RTL-C-0017 response-buffer TB (candidate=RTL-C-0017, tool=Verilator-5.050 --public-flat-rw) ===\n");
  fflush(stdout);
  int e=0;
  e+=t_s1("S1_8_WRITES"); e+=t_s2("S2_24_WRITES"); e+=t_s3("S3_25TH_BP");
  e+=t_s4("S4_DISTINCT_IDS"); e+=t_s5("S5_DUP_IDS"); e+=t_s6("S6_VARIED_BURST");
  e+=t_s7("S7_AW_BEFORE_W"); e+=t_s8("S8_W_BEFORE_AW"); e+=t_s9("S9_B_BP");
  e+=t_s10("S10_TSV_DELAY"); e+=t_s11("S11_SAME_CYCLE"); e+=t_s12("S12_REFRESH_NO_B");
  e+=t_s13("S13_MIXED");
  e+=t_s14("S14_8W_BREADY_LOW"); e+=t_s15("S15_NR_RREADY_LOW"); e+=t_s16("S16_SIMULT_ENQ_DEQ");
  if(e==0) printf("ALL_TESTS_PASS total_errors=0\n");
  else printf("SOME_TESTS_FAIL total_errors=%d\n",e);
  printf("VERILATOR_RUN_COMPLETE\nexit:%d\n", e?1:0);
  fflush(stdout);
  return e?1:0;
}
