# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:40 CST
# hostname  : Practical_Training.(none)
# pid       : 602416
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39293' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZDLTsJQEIY/TIzGsOBFsN4SIXGjCxITN97WhItgSaGkRVzqs/kEPoJvUr9DoaaP4DTT888/88+cObCzq4+iKErY+NlxDeoW4r06c/9ZO2H/L3mgH9JmwpK1uCkeMmDFiFfjlvGClD7vsrE8HMktyWRnRt9EVqbMeRHldPzfWDs0TsRjz1zl1D658VRt8Dd7hhmxOLFmtcmuRZncRB9t7hHbe2EmU1F2KFGbUy6ddkGXk+qLVKZWzNWG6T1ueeCRJ6f1uOaZO3G03bdf7RHucq4+42z7IuEFEvHXP97vuNpC+wXxelis' '-bridge_url' '172.17.220.8:39419' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- FIRST_FAULT partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 m01_first_fault_aggregator (faithful FPV model of inline
# aggregator at gpgpu_chiplet_top.sv:1110-1296). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/src/wp_first_fault_fpv_top.sv
elaborate -top wp_first_fault_fpv_top
clock clk_sys
reset -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIRST_FAULT/logs/fpv_results.txt
exit -force
