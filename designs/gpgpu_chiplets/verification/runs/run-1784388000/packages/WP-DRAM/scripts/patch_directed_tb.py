import re, os
p = os.path.join(os.environ['WPKG'], 'src', 'tb_dram_rtlc0014_id_chain.cpp')
with open(p) as f:
    s = f.read()

# (a) Add a helper that uses Verilator's word-by-word zeroing for VlWide<N>.
HELPER = r'''
// -----------------------------------------------------------------------
// VlWide<N> assignment helpers (1024-bit axi_wdata, 128-bit axi_wstrb cannot
// be assigned from scalars — must write each 32-bit word).
// -----------------------------------------------------------------------
template <class T>
static inline void vl_zero(T& w) {
    for (size_t i = 0; i < (sizeof(w) / sizeof(uint32_t)); i++) {
        ((uint32_t*)&w)[i] = 0u;
    }
}

template <class T>
static inline void vl_ones(T& w) {
    for (size_t i = 0; i < (sizeof(w) / sizeof(uint32_t)); i++) {
        ((uint32_t*)&w)[i] = 0xFFFFFFFFu;
    }
}
'''

# Insert helpers just before the BB marker helpers block
s2 = re.sub(
    r'(// -----------------------------------------------------------------------\n// BB marker helpers\n// -----------------------------------------------------------------------)',
    HELPER + r'\n\1',
    s, count=1
)

# Replace scalar assignments to wide ports:
#   dut->axi_wdata   = 0;     ->  vl_zero(dut->axi_wdata);
#   dut->axi_wstrb   = 0;     ->  vl_zero(dut->axi_wstrb);
#   dut->axi_wstrb   = ~0ull; ->  vl_ones(dut->axi_wstrb);
s2 = re.sub(r'dut->axi_wdata\s*=\s*0\s*;', 'vl_zero(dut->axi_wdata);', s2)
s2 = re.sub(r'dut->axi_wstrb\s*=\s*0\s*;', 'vl_zero(dut->axi_wstrb);', s2)
s2 = re.sub(r'dut->axi_wstrb\s*=\s*~0ull\s*;', 'vl_ones(dut->axi_wstrb);', s2)

# Sanity: nothing else references wide-port scalar writes
with open(p, 'w') as f:
    f.write(s2)
print('patched', p)

# Quick audit
import subprocess
r = subprocess.run(['grep', '-n', '-E', r'dut->axi_(wdata|wstrb)\s*=', p], capture_output=True, text=True)
print('--- remaining wide-port assignments ---')
print(r.stdout)
