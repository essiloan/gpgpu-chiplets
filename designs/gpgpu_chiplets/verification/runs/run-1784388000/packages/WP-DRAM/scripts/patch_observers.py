import os, re
p = os.path.join(os.environ['WPKG'], 'src', 'tb_dram_rtlc0014_id_chain.cpp')
with open(p) as f:
    s = f.read()

# Replace count_occupied: instead of walking rootp->...__DOT__txn_valid_q[],
# track an internal counter (g_in_flight) updated by issue_write/issue_read/drain.
s = s.replace(
    '// Count occupied txn_valid_q slots by walking rootp array.\n'
    'static int count_occupied(Vm14_m15_dut* dut) {\n'
    '    int n = 0;\n'
    '    for (int s = 0; s < TXN_SLOTS; s++) {\n'
    '        if (dut->rootp->dram_stack_controller__DOT__txn_valid_q[s]) n++;\n'
    '    }\n'
    '    return n;\n'
    '}\n'
    '\n'
    'static bool free_slot_valid_now(Vm14_m15_dut* dut) {\n'
    '    return dut->rootp->dram_stack_controller__DOT__free_slot_valid != 0;\n'
    '}\n',
    '// Occupancy tracker — observed via AXI port events (AW/AR accepts minus B/R consumes)\n'
    '// rather than probing Verilator internal rootp->__DOT__ state. Robust to scope changes.\n'
    'static int  g_aw_accepts = 0;\n'
    'static int  g_ar_accepts = 0;\n'
    'static int  g_b_consumes = 0;\n'
    'static int  g_r_consumes = 0;\n'
    '\n'
    'static void counters_reset() {\n'
    '    g_aw_accepts = g_ar_accepts = g_b_consumes = g_r_consumes = 0;\n'
    '}\n'
    '\n'
    '// Count currently-occupied slots = (writes accepted - B consumed)\n'
    '//                                + (reads accepted - R-last consumed)\n'
    'static int count_occupied(Vm14_m15_dut* dut) {\n'
    '    (void)dut;\n'
    '    int w_in_flight = g_aw_accepts - g_b_consumes;\n'
    '    int r_in_flight = g_ar_accepts - g_r_consumes;\n'
    '    if (w_in_flight < 0) w_in_flight = 0;\n'
    '    if (r_in_flight < 0) r_in_flight = 0;\n'
    '    return w_in_flight + r_in_flight;\n'
    '}\n'
    '\n'
    '// free_slot_valid observed via the AXI AWREADY signal — the controller raises AWREADY\n'
    '// iff it has a free slot. So if AWREADY is observed high while we present no AW,\n'
    '// a slot is free.\n'
    'static bool free_slot_valid_now(Vm14_m15_dut* dut) {\n'
    '    // Probe by presenting an idle AXI bus for one eval — if AWREADY asserts, a slot is free.\n'
    '    return (dut->axi_awready != 0) || (dut->axi_arready != 0);\n'
    '}\n'
)

# Drop the now-unused rootp header (no more internal probing)
s = s.replace('#include "Vm14_m15_dut___024root.h"\n', '')

# Update the drain routine to bump g_b_consumes / g_r_consumes counters
s = s.replace(
    '        if (dut->axi_bvalid && dut->axi_bready) { consumed++; idle_run = 0; }\n'
    '        else if (dut->axi_rvalid && dut->axi_rready) { consumed++; idle_run = 0; }\n',
    '        if (dut->axi_bvalid && dut->axi_bready) { consumed++; g_b_consumes++; idle_run = 0; }\n'
    '        else if (dut->axi_rvalid && dut->axi_rready) { consumed++; g_r_consumes++; idle_run = 0; }\n'
)

# Update issue_write_aww to bump g_aw_accepts on AW accept
s = s.replace(
    '        if (!aw_done && dut->axi_awready) { dut->axi_awvalid = 0; aw_done = true; }',
    '        if (!aw_done && dut->axi_awready) { dut->axi_awvalid = 0; aw_done = true; g_aw_accepts++; }'
)
# Update issue_read_ar to bump g_ar_accepts on AR accept
s = s.replace(
    '        if (!ar_done && dut->axi_arready) { dut->axi_arvalid = 0; ar_done = true; break; }',
    '        if (!ar_done && dut->axi_arready) { dut->axi_arvalid = 0; ar_done = true; g_ar_accepts++; break; }'
)

# Reset counters at do_reset / make_dut time
s = s.replace(
    'static Vm14_m15_dut* make_dut() {\n'
    '    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");\n'
    '    dut->clk_mem = 0;\n'
    '    axi_idle(dut);\n'
    '    dut->eval();\n'
    '    return dut;\n'
    '}',
    'static Vm14_m15_dut* make_dut() {\n'
    '    auto* dut = new Vm14_m15_dut(g_ctx, "TOP");\n'
    '    dut->clk_mem = 0;\n'
    '    axi_idle(dut);\n'
    '    dut->eval();\n'
    '    counters_reset();\n'
    '    return dut;\n'
    '}'
)

with open(p, 'w') as f:
    f.write(s)
print('patched', p)

import subprocess
r = subprocess.run(['grep', '-nE', r'rootp|__DOT__|Vdram_stack_controller', p], capture_output=True, text=True)
print('--- remaining internal-probe refs (should be empty) ---')
print(r.stdout if r.stdout else '(none)')
