import os
p = os.path.join(os.environ['WPKG'], 'src', 'tb_dram_rtlc0014_tracer.cpp')
with open(p) as f: s = f.read()
# Add b_valid_q edge tracking
s2 = s.replace(
    'int prev_tsv_rvalid = 0;\n    int prev_tsv_status_valid = 0;',
    'int prev_tsv_rvalid = 0;\n    int prev_tsv_status_valid = 0;\n'
    '    int prev_b_valid_q = 0;\n'
    '    int b_valid_q_rising_edges = 0;\n'
    '    int b_valid_q_cycles_high = 0;\n'
    '    std::vector<uint8_t> b_id_at_rising_edge;'
)
# In both tick loops, add b_valid_q edge tracking
s2 = s2.replace(
    '            if (tsv_rv && !prev_tsv_rvalid) {\n'
    '                tsv_rvalid_pulses++;\n'
    '                b_id_at_pulse.push_back((uint8_t)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_id_q);\n'
    '            }\n',
    '            if (tsv_rv && !prev_tsv_rvalid) {\n'
    '                tsv_rvalid_pulses++;\n'
    '                b_id_at_pulse.push_back((uint8_t)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_id_q);\n'
    '            }\n'
    '            int b_valid_now = dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_valid_q;\n'
    '            if (b_valid_now) b_valid_q_cycles_high++;\n'
    '            if (b_valid_now && !prev_b_valid_q) {\n'
    '                b_valid_q_rising_edges++;\n'
    '                b_id_at_rising_edge.push_back((uint8_t)dut->rootp->m14_m15_dut__DOT__u_m14__DOT__b_id_q);\n'
    '            }\n'
    '            prev_b_valid_q = b_valid_now;\n'
)
s2 = s2.replace(
    '    printf("  b_handshakes=%d\\n", b_handshakes);',
    '    printf("  b_handshakes=%d\\n", b_handshakes);\n'
    '    printf("  b_valid_q_rising_edges=%d\\n", b_valid_q_rising_edges);\n'
    '    printf("  b_valid_q_cycles_high=%d\\n", b_valid_q_cycles_high);\n'
    '    printf("  b_id_at_rising_edge (first 8):");\n'
    '    for (size_t k = 0; k < b_id_at_rising_edge.size() && k < 8; k++) printf(" %02x", b_id_at_rising_edge[k]);\n'
    '    printf(" (count=%zu)\\n", b_id_at_rising_edge.size());'
)
with open(p,'w') as f: f.write(s2)
print('patched')
