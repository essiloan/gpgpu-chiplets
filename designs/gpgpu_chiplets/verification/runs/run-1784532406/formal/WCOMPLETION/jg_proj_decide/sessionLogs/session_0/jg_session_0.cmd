# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 21:40:56 CST
# hostname  : Practical_Training.(none)
# pid       : 3992519
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38935' '-style' 'windows' '-exitonerror' '-data' 'AAACXXic1ZHLSsNQFEVXBVHEgT9S36+BI8WB4BMEh6GNpqbEtiS1DvUTHTn2T+K6ubQS/8ALJ2fvfc49jxuYn5P3uq4j7HzPtQ7tE/hSW7n7aHlY/g2uaKt0yZgwE6+L+/SYkvIs35CPGJPwppqrw5rahFJ1KPtky8wxLzyJKo79nprblxfiR33lzYF1KvnAu8FerRl65OLCnGkTnYlKtUxLmzlya4+MlN6IFSLqssOR3fY5YI9d/TaHRjPzS6fpNd0fOOOGK2655Jx7LmTX6kNnSBZbJM2Uqb2Cjy8SXqAQf/3L/eL/TPTZn+02F5t5fgCb310T' '-bridge_url' '172.17.220.8:37373' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_decide/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_decide/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv_ff_decide.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_decide/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 400s
prove -property { wp_wc_ff_top.COV_M14_READY }
prove -property { wp_wc_ff_top.COV_WRITE_DISPATCH }
prove -property { wp_wc_ff_top.COV_WRITE_DUE }
prove -property { wp_wc_ff_top.COV_B_ENQUEUE }
prove -property { wp_wc_ff_top.COVER_MW2_COLLISION }
