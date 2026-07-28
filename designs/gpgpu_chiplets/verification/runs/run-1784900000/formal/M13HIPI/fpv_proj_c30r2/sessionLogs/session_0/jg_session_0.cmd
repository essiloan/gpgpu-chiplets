# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:35 CST
# hostname  : Practical_Training.(none)
# pid       : 601991
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40839' '-style' 'windows' '-exitonerror' '-data' 'AAACOXic1ZBLDsFQGIUPiRAxsBHqlSAxMmIgYQXiVSrVNq3HkHVZgWXYSX1XqXQJ/ubvPef8z3ulrw2ucRwnMPf8ajllzfB8VpndMqdU+AWLeEk12Qp0BlfASy101Eo7eBXuyddcF1QHXSqjBQpR97CHLDJ9HbQBRerxH5K7hLvgNWdE5ZY+EXxLrfETPc0MB+ySc3xHz6AQzcZX7z0centEQiqSDgmqqaku0zrqq5F+FpU+GQdqzfQJWW2NNNYUtz73nKf7mx3a1IVqfV7C3NwF3//wXvV0e+wFLfNVjA==' '-bridge_url' '172.17.220.8:41501' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- M13HIPI partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Per-property 120s.
# Carries P_gate_admission_req_mailbox_ready (M5-equivalence proof) + P2.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M13HIPI/logs/fpv_results.txt
exit -force
