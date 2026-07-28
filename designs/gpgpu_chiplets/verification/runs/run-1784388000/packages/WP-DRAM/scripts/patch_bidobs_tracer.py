import os
p = os.path.join(os.environ['WPKG'], 'src', 'tb_dram_rtlc0014_bid_observer.cpp')
with open(p) as f: s = f.read()
# Add tsv_rvalid pulse counting + b_id_q capture to the test
patch = '''
    // Trace: count tsv_rvalid pulses + capture b_id_q at each pulse
    int tsv_rvalid_pulses = 0;
    std::vector<uint8_t> b_id_q_samples;
    Verilated::traceEverOn(true);
'''
# Insert the trace decls after the Phase-A loop, before Phase B.
# Just inject trace counters into the drain loop.
s2 = s.replace(
    "    // Phase B: collect all 24 B-responses",
    "    // Trace counters\n    int tsv_rvalid_pulses = 0;\n    int tsv_status_valid_pulses = 0;\n    int b_id_q_changes = 0;\n    uint8_t prev_b_id_q = 0;\n\n    // Phase B: collect all 24 B-responses"
)
# Add tsv signal observation — but these are INTERNAL to the controller (not exposed on m14_m15_dut ports).
# Simpler approach: also count axi_bvalid edges and capture bid at each edge.
# The TB already does this. The issue is just that all observed bids are 0x27.
# Add an info print of the bid samples already collected.
s2 = s2.replace(
    "    if (g_errors) {",
    "    printf(\"  [info] OBL25 first 8 observed bids:\");\n"
    "    for (size_t k = 0; k < observed_bids.size() && k < 8; k++) printf(\" %02x\", observed_bids[k]);\n"
    "    printf(\"\\n\");\n"
    "    printf(\"  [info] OBL25 last 8 observed bids:\");\n"
    "    for (size_t k = (observed_bids.size()>8)?observed_bids.size()-8:0; k < observed_bids.size(); k++) printf(\" %02x\", observed_bids[k]);\n"
    "    printf(\"\\n\");\n"
    "    if (g_errors) {"
)
with open(p,'w') as f: f.write(s2)
print('patched tracer')
