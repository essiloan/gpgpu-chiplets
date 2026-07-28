# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 10:06:38 CST
# hostname  : Practical_Training.(none)
# pid       : 1051903
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40445' '-style' 'windows' '-exitonerror' '-data' 'AAACU3ic1ZHJSsNQGIW/CqJIF75InaeFK8WF4AiCy9BWM5TYlqTWpT6fS5/AN4lfbmglj9Afbu45559zYWHnn1VVNbDzu9A6tK3ma23l8at1w/q/c8OzSY+YKXNxVzygz4whqXxbPmZCxIdqpg5balMK1ZHsm10jJ7zxKio583th7ECei1+8SzMT65TyxNz6vFuz7pGJc2NmwTsXFWqxZxjmyKw91lOY0VRoUI99Tu12xDGHHHjvcaI3Nr5wmn7o/swl99zywA1XPHEtu1MfOUO03CKSpWY0/6LePRf/rORmSZi5tH5kZBHeLGVnuZX2B84XW0M=' '-bridge_url' '172.17.220.8:33691' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_gha/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_gha/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/ghost_arith.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_gha/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ghost_top.sv
elaborate -top wp_wc_ghost_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 300s
prove -property { wp_wc_ghost_top.AUX_ARITH }
