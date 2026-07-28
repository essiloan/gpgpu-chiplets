import os, re
p = os.path.join(os.environ['WPKG'], 'src', 'tb_dram_rtlc0014_id_chain.cpp')
with open(p) as f:
    s = f.read()

# Replace include headers
s = s.replace('#include "Vdram_stack_controller.h"',
              '#include "Vm14_m15_dut.h"')
s = s.replace('#include "Vdram_stack_controller___024root.h"',
              '#include "Vm14_m15_dut___024root.h"')

# Global rename of the verilator-emitted class name
s = re.sub(r'\bVdram_stack_controller\b', 'Vm14_m15_dut', s)

# Remove stale tsv_* and temp_* assignments in axi_idle (these were driven against
# the bare controller; the harness handles them internally now).
for name in ['tsv_cmd_ready', 'tsv_rdata', 'tsv_rcheck', 'tsv_rvalid',
             'tsv_rtag', 'tsv_status_valid', 'tsv_status', 'temp_warn', 'temp_crit']:
    s = re.sub(r'^[ \t]*dut->' + name + r'[ \t]*=[ \t]*[^;]+;[ \t]*\n', '', s, flags=re.M)
    s = re.sub(r'^[ \t]*vl_zero\(dut->' + name + r'\);[ \t]*\n', '', s, flags=re.M)

with open(p, 'w') as f:
    f.write(s)
print('patched', p)

import subprocess
r = subprocess.run(['grep', '-nE', r'dut->(tsv_|temp_)', p], capture_output=True, text=True)
print('--- remaining stale signal refs (should be empty) ---')
print(r.stdout if r.stdout else '(none)')
