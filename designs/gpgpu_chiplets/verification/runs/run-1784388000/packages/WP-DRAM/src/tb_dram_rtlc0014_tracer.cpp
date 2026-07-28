// tb_dram_rtlc0014_tracer.cpp
// Trace: count tsv_rvalid pulses and sample b_id_q at each pulse, AND at each B-handshake.
// Built with --public-flat so internal hierarchical signals are accessible.
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <vector>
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

int main(int argc, char** argv) {
    (void)argc; (void)argv;
    g_ctx = new VerilatedContext;
    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");
    dut->clk_mem = 0; axi_idle(dut); dut->eval();
    dut->rst_mem_n = 0;
    for (int i = 0; i < 4; i++) tick(dut);
    dut->rst_mem_n = 1; tick(dut);
    int done = -1;
    for (int i = 0; i < 4300; i++) { tick(dut); if (dut->init_done) { done = i; break; } }
    printf("INIT_DONE_AT:%d\n", done);

    int tsv_rvalid_pulses = 0;
    int tsv_status_valid_pulses = 0;
    int b_handshakes = 0;
    std::vector<uint8_t> b_id_at_pulse;
    std::vector<uint8_t> b_id_at_handshake;
    std::vector<uint8_t> bid_observed;
    int prev_tsv_rvalid = 0;
    int prev_tsv_status_valid = 0;
    int prev_b_valid_q = 0;
    int b_valid_q_rising_edges = 0;
    int b_valid_q_cycles_high = 0;
    std::vector<uint8_t> b_id_at_rising_edge;

    // Fire 24 writes with distinct ids, collecting traces
    for (int i = 0; i < 24; i++) {
        uint8_t id = (uint8_t)(0x10 + i);
        uint64_t addr = 0x00000000A0000000ULL + (uint64_t)i * 0x100ULL;
        dut->axi_awvalid = 1;
        dut->axi_awaddr = addr;
        dut->axi_awid = id;
        dut->axi_awlen = 0; dut->axi_awsize = 6; dut->axi_awburst = 1;
        vl_zero(dut->axi_wdata); vl_zero(dut->axi_wstrb);
        dut->axi_wvalid = 1; dut->axi_wlast = 1;
        dut->axi_bready = 1;
        bool aw_done = false, w_done = false;
        for (int t = 0; t < 400; t++) {
            tick(dut);
            // Observe internal pulses
            int tsv_rv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rvalid;
            int tsv_sv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_status_valid;
            if (tsv_rv && !prev_tsv_rvalid) {
                tsv_rvalid_pulses++;
                b_id_at_pulse.push_back((uint8_t)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_id_q);
            }
            int b_valid_now = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q;
            if (b_valid_now) b_valid_q_cycles_high++;
            if (b_valid_now && !prev_b_valid_q) {
                b_valid_q_rising_edges++;
                b_id_at_rising_edge.push_back((uint8_t)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_id_q);
            }
            prev_b_valid_q = b_valid_now;
            if (tsv_sv && !prev_tsv_status_valid) {
                tsv_status_valid_pulses++;
            }
            prev_tsv_rvalid = tsv_rv;
            prev_tsv_status_valid = tsv_sv;
            if (dut->axi_bvalid && dut->axi_bready) {
                b_handshakes++;
                b_id_at_handshake.push_back((uint8_t)dut->axi_bid);
                bid_observed.push_back((uint8_t)dut->axi_bid);
            }
            if (!aw_done && dut->axi_awready) { dut->axi_awvalid = 0; aw_done = true; }
            if (!w_done && dut->axi_wready) { dut->axi_wvalid = 0; dut->axi_wlast = 0; w_done = true; }
            if (aw_done && w_done) break;
        }
    }
    axi_idle(dut);
    dut->axi_bready = 1;
    // Drain remaining
    for (int t = 0; t < 8000; t++) {
        tick(dut);
        int tsv_rv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_rvalid;
        int tsv_sv = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__tsv_status_valid;
        if (tsv_rv && !prev_tsv_rvalid) {
            tsv_rvalid_pulses++;
            b_id_at_pulse.push_back((uint8_t)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_id_q);
        }
        if (tsv_sv && !prev_tsv_status_valid) {
            tsv_status_valid_pulses++;
        }
        prev_tsv_rvalid = tsv_rv;
        prev_tsv_status_valid = tsv_sv;
        if (dut->axi_bvalid && dut->axi_bready) {
            b_handshakes++;
            b_id_at_handshake.push_back((uint8_t)dut->axi_bid);
            bid_observed.push_back((uint8_t)dut->axi_bid);
        }
        if (b_handshakes >= 24) break;
    }
    printf("TRACE_SUMMARY:\n");
    printf("  tsv_rvalid_pulses=%d\n", tsv_rvalid_pulses);
    printf("  tsv_status_valid_pulses=%d\n", tsv_status_valid_pulses);
    printf("  b_handshakes=%d\n", b_handshakes);
    printf("  b_valid_q_rising_edges=%d\n", b_valid_q_rising_edges);
    printf("  b_valid_q_cycles_high=%d\n", b_valid_q_cycles_high);
    printf("  b_id_at_rising_edge (first 8):");
    for (size_t k = 0; k < b_id_at_rising_edge.size() && k < 8; k++) printf(" %02x", b_id_at_rising_edge[k]);
    printf(" (count=%zu)\n", b_id_at_rising_edge.size());
    printf("  b_id_at_pulse (first 8):");
    for (size_t k = 0; k < b_id_at_pulse.size() && k < 8; k++) printf(" %02x", b_id_at_pulse[k]);
    printf(" (count=%zu)\n", b_id_at_pulse.size());
    printf("  b_id_at_handshake (first 8):");
    for (size_t k = 0; k < b_id_at_handshake.size() && k < 8; k++) printf(" %02x", b_id_at_handshake[k]);
    printf(" (count=%zu)\n", b_id_at_handshake.size());
    printf("  bid_observed (first 8):");
    for (size_t k = 0; k < bid_observed.size() && k < 8; k++) printf(" %02x", bid_observed[k]);
    printf(" (count=%zu)\n", bid_observed.size());
    dut->final(); delete dut; delete g_ctx; g_ctx = nullptr;
    printf("VT_RUN_COMPLETE\n");
    return 0;
}
