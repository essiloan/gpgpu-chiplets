# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:23:22 CST
# hostname  : Practical_Training.(none)
# pid       : 4056038
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41137' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZDLTsJQFEUXJEZDHPgj+MTHwJHGgYkvEhKGDaDFkhZIW3GoH+hH+Cd1tRVMP8GbnHv23ud1z4X1ufwoiqKGre+11qJ5St5uKv3Phoetv+C2tkOXkCUr8a54zIicCa/yPfmcBQHvqpE6dNSWpKoz2RcHZi5IeBFlXHhfmTuWx+JnfWbl1D6ZfGptaW/2LGdE4ticvIquRKlaqE2qd0T2nhtJrag71KjLEedO63HKCcf6Q86MhuanvmZUTR9yzSP3PHHHDQNuZQ/qM98QbLYIzE/csPf7G+X28b/dLbFH7h0YG1q7v9nH8wNRjVny' '-bridge_url' '172.17.220.8:33429' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw4/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw4/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_MW4.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw4/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW4_DROP_DUE_ON_FULL /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.g_wprop[0].P5_NO_DUE_LOST }
