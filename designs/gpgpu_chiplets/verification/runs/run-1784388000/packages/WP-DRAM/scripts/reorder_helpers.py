import os, re
p = os.path.join(os.environ['WPKG'], 'src', 'tb_dram_rtlc0014_id_chain.cpp')
with open(p) as f:
    s = f.read()

# Cut the counter+observer block from its current location (after make_dut) and paste it
# right BEFORE "// Helpers" (which precedes make_dut).
COUNTER_BLOCK = '''// Occupancy tracker — observed via AXI port events (AW/AR accepts minus B/R consumes)
// rather than probing Verilator internal rootp->__DOT__ state. Robust to scope changes.
static int  g_aw_accepts = 0;
static int  g_ar_accepts = 0;
static int  g_b_consumes = 0;
static int  g_r_consumes = 0;

static void counters_reset() {
    g_aw_accepts = g_ar_accepts = g_b_consumes = g_r_consumes = 0;
}

// Count currently-occupied slots = (writes accepted - B consumed)
//                                + (reads accepted - R-last consumed)
static int count_occupied(Vm14_m15_dut* dut) {
    (void)dut;
    int w_in_flight = g_aw_accepts - g_b_consumes;
    int r_in_flight = g_ar_accepts - g_r_consumes;
    if (w_in_flight < 0) w_in_flight = 0;
    if (r_in_flight < 0) r_in_flight = 0;
    return w_in_flight + r_in_flight;
}

// free_slot_valid observed via AWREADY/ARREADY — the controller raises AWREADY iff a slot is free.
static bool free_slot_valid_now(Vm14_m15_dut* dut) {
    return (dut->axi_awready != 0) || (dut->axi_arready != 0);
}

'''

# Remove the existing counter block (located between make_dut and issue_write_aww)
# Find and remove the existing counter+observer block
s = re.sub(
    r'// Occupancy tracker — observed via AXI port events.*?static bool free_slot_valid_now\(Vm14_m15_dut\* dut\) \{\n    return \(dut->axi_awready != 0\) \|\| \(dut->axi_arready != 0\);\n\}\n\n',
    '',
    s, count=1, flags=re.DOTALL
)

# Insert it BEFORE the "// Helpers" banner
s = re.sub(
    r'(// -----------------------------------------------------------------------\n// Helpers\n// -----------------------------------------------------------------------\n)',
    COUNTER_BLOCK + r'\1',
    s, count=1
)

with open(p, 'w') as f:
    f.write(s)
print('reordered helpers')
