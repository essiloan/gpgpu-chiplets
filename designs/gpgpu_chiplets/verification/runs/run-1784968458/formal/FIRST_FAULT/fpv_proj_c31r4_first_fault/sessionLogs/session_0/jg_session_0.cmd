# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:54:19 CST
# hostname  : Practical_Training.(none)
# pid       : 197276
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40655' '-style' 'windows' '-exitonerror' '-data' 'AAACYXic1ZHNasJQEIWPgijiwhexIrX+QDftQih0o9V1iD/RlNTITbTL+mx9ki59i/jdm6rkEbwwmTN/58wQ6fKef7Isy2Hp75IrqfhsXC5mxseClyq3YhWrqaVAOx3ADfBcvlIttCFuEm8Vy9M32ZB83m/rEfhXbfpifWkFSjTg+0rnnDgCL/EJc2tYEuI1Otb2MFqFEBzRk7rqAWTIBdjCbRHCvaVimMgZctRSR33Uuhqq5/yT0w7oN2zjO/WR3jTRh6aojfSimd7B7f9rH65X1OHbMRfrk+h0xzd51zvsLo8wGng8p27QSh320Yvcv+SdAbWkXgc=' '-bridge_url' '172.17.220.8:45513' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/fpv_proj_c31r4_first_fault/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/fpv_proj_c31r4_first_fault/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/fpv_proj_c31r4_first_fault/.tmp/.postCmds.tcl'
# fpv.tcl -- FIRST_FAULT partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 m01_first_fault_aggregator (faithful FPV model of inline
# aggregator at gpgpu_chiplet_top.sv:1110-1296). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/src/wp_first_fault_fpv_top.sv
elaborate -top wp_first_fault_fpv_top
clock clk_sys
reset -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/logs/fpv_results.txt
exit -force
