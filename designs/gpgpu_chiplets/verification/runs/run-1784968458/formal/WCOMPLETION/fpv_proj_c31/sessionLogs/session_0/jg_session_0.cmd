# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:46:36 CST
# hostname  : Practical_Training.(none)
# pid       : 4127668
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39705' '-style' 'windows' '-exitonerror' '-data' 'AAACRXic1ZDLSsNQFEVXhaJIB/2R+kCxLThSHAg+QXBY2mraSGxLUutQv82xH+GfxHVvaCWf4IGTu/c+78DaTj/Ksqxg42etNahb4Ft15f6z9kLzL7it79AhYcFK3BKPGLJkzFTels+YM+BdNVWHXbUFueqL7Jt9M+e88iwq6Pk9M3ckz8RPvoWVE/sU8om1wd/sGWak4sycZYyuRLlaoo/jHqm9Z0ZyK6oOFepwSNdpx/Q5iKjHidHE/NxthnH6I+fccs0dV1zwwKXsJmaFewebO8IuR3as/ka4PhN//ePb9jZXaL+kTlgb' '-bridge_url' '172.17.220.8:36273' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + AUTHORIZED M15
# abstraction. Carries P1-P7/L1 + CORRECTED G_BIND/P_ALLOC_SINGLE_ARM/P_SCHED_SINGLE_EMIT.
# Per-property time limit 120s; prove -all.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
