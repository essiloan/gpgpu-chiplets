# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:46:18 CST
# hostname  : Practical_Training.(none)
# pid       : 4126247
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39053' '-style' 'windows' '-exitonerror' '-data' 'AAACRXic1ZBNTsJgFEUPJkZjHLgRQKJRSJzIgMTEiYJjAmihpgJpEYe6Nscuwp2U87WA6RJ8yet3733/hZ3dfOZ5XsLa706rUbXAD6rKw1flhcO/4JF+TJ2IJWvxqXjMiBUTZvIz+ZwFQz5UY3U4UVuSqr7KfmiaueCNF1FG22/X3LE8ET/7ZlZO7ZPJp9YGf7dnmBGLE3NWRXQtStUifVLsEdt7biS1ouxQojotrp12SYfzArW5MhqZn7rNqJje445H+gyc1uOWJ+7Fze29w/0dYZcLO5Z/I1yfiL//8W2N/RXaBreWWD8=' '-bridge_url' '172.17.220.8:46465' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- FIRST_FAULT partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 m01_first_fault_aggregator (faithful FPV model of inline
# aggregator at gpgpu_chiplet_top.sv:1110-1296). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/src/wp_first_fault_fpv_top.sv
elaborate -top wp_first_fault_fpv_top
clock clk_sys
reset -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIRST_FAULT/logs/fpv_results.txt
exit -force
