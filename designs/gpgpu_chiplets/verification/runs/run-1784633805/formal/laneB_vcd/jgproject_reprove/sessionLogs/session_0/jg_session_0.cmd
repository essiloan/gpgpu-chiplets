# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 22:50:30 CST
# hostname  : Practical_Training.(none)
# pid       : 2799114
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:46151' '-style' 'windows' '-exitonerror' '-data' 'AAACV3ic1ZFbDsFAFIZ/EiHiwUbc4vrgyQ6sQNxKmyqZVj2yQg9WYCf1TSdI7cBppuc//7nPSG+ZXrMsc7D0fHMlFcXa5SIzvxW0VPk6q5yaWvJ0UgpugFdaKtFae+wmdqSjFrrA+vBSHe4kAxtgPdQh8qiDtqBYE/4zYlfYIXiDjsncUSfG3pFrz5matocPDolJcm8KMnAeZ53P4VM7wmPIcBUcaqmnMd0GGqnPN1FXQ7we8YZplnn3EB1Rc0a3lIobuCDv7+bfwiX4DMhxdgJ3J/YOQvD97zZ0r/m7VfuzEfIC+sxebQ==' '-bridge_url' '172.17.220.8:43759' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_reprove/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_reprove/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/fpv_reprove.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_reprove/.tmp/.postCmds.tcl'
# Lane-B re-prove on FIXED harness. All 4 target properties must be PROVEN.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/wp_wcompletion_fpv_top_fixed.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
assert -disable *
assert -enable {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM}
assert -enable {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0}
assert -enable {wp_wcompletion_fpv_top.P_ALLOC_GHOST_BIND}
assert -enable {wp_wcompletion_fpv_top.P_ALLOC_NO_LIVE_REUSE}
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
