# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:14:57 CST
# hostname  : Practical_Training.(none)
# pid       : 4043472
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33385' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZDLTsJQFEUXJkZiHPgjCIqvgSONAxKfiQnDBtBiSQukrTjUD/Qj/JO62gqmn+BNzj177/O658L6XHwURVHD1vdaa9E8Jd9qKo+fDQ/bf8EdrU2HkCUr8Z54zIicCa/yffmcBQHvqpE67KotSVVnsi+6Zi5IeBFlnHtfmjuWx+JnfWbl1D6ZfGptaW/2LGdE4ticvIquRKlaqE2qd0T2nhtJrag71KjDIWdOO+aEPkf6HqdGQ/NTXzOqpg+54p5bHrjhmicGsjv1mW8INlsE5idu2P/9jXL7+N/ultgj9w6MDa0/2Ozj+QFQm1nw' '-bridge_url' '172.17.220.8:43409' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw3/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw3/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_MW3.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw3/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW3_OFF_BY_ONE /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.g_wprop[0].P3_COMMIT_BOUNDARY }
