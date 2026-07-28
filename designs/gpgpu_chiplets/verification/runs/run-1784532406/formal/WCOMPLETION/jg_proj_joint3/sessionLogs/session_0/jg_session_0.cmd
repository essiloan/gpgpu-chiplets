# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 09:46:39 CST
# hostname  : Practical_Training.(none)
# pid       : 1022682
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38609' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZBJTsNAEEVfkCIQYsFFwhQCLFiBWCAxSkgsrUwOjowd2SEs4XgsOQI3Mc82SeQjUFJ1//+ruoaGpZ1/FEVRw9bPUmvRtJJvNJXHz8YN7XVwU9+iQ8iMhXhHPKDPnCEv8l15QkrAu2qkDttqMzLVqeybfTNTXhmLcs48L8wdyGPxyDv35cQ6uXzi29LfrFn2iMSxOfMquhBlaqE+rOaIrJ0YyXxRV6hRh0NO7XZMjy5H3gecGA3Nz5ymX3V/5pJ7bnnghiueuJbdqU+dIVhtEeipnRL7df9+pPyBWPz1T/db77O32kX7BXN8WiE=' '-bridge_url' '172.17.220.8:45597' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint3/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint3/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/joint3.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint3/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_joint3_top.sv
elaborate -top wp_wc_joint3_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 500s
prove -all
