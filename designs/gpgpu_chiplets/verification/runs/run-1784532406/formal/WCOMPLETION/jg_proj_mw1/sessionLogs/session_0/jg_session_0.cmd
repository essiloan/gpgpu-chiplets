# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:08:00 CST
# hostname  : Practical_Training.(none)
# pid       : 4030481
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40753' '-style' 'windows' '-exitonerror' '-data' 'AAACZXic1ZBJTsNQEERfkBAIseAiAcK8YMWwQCIBpKAsrSTg4MgZZJtkCefjFCy4h3m2lSAfgS99d1V1df9uw+pcfuR5XsHG90prUD8F36grT5+1CJt/yS3vNk1C5izEu+IBfTKGvMn35FNmBCxVI3XYUZuTqI5lXxzonDHhVZRy4fdK70Aei1+MqZUj+6TykbXFfbdn8UYkjvVkZXYhStRC77CcI7L31ExiRdWhQk1anPvaCaccc2Q85MxsqD9xmn75eo9rHmjzyD23dLmTddTHzhCstwj0L+1X/Yti91j88y83m9gjc4K2jpaxox6U3mdxlxtRT7S/3tPzCzi5XUQ=' '-bridge_url' '172.17.220.8:43815' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mw1/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mw1/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mut_MW1_NO_COUNTDOWN.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mw1/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW1_NO_COUNTDOWN /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 500s
prove -property { wp_wc_ff_top.g_wprop[0].P7_DECR }
