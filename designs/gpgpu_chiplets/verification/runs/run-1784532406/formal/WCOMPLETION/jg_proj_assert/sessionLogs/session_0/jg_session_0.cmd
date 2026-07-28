# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 20:27:17 CST
# hostname  : Practical_Training.(none)
# pid       : 3846858
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39443' '-style' 'windows' '-exitonerror' '-data' 'AAACYXic1ZHLSsNAFIa/CqJIF75Ivd8WrhQXgreC4DK01dSU2JYkVlzpI7p25ZvEbxLbkkdwwuT8/3/OnMsMzNfpR1mWNWz9zLUWzRX4SlPpfjYsrC6da+51OsRMmYnb4j49CgY8yzflYyZEvKkm6rChNiVTHcm+2DZywgtPopwT/2fG9uWp+FGbe3Jonlw+9GzYr+YMNRJxakxReWeiTC12D6o+EnOP9WSeqDPUqMMux1Y74JB99rQ7HOmNjc/spldVf+CcW66544oL7rmU3aiP7CFaTBEZnfuF2sXfjYQbSMXf/3K++j2bc0VVpZR3thbTuX4BVTledQ==' '-bridge_url' '172.17.220.8:34997' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_assert/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_assert/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv_assert_only.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_assert/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 15s
prove -all -asserts
