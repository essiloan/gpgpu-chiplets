# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 22:33:13 CST
# hostname  : Practical_Training.(none)
# pid       : 2756360
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39393' '-style' 'windows' '-exitonerror' '-data' 'AAACR3ic1ZFJDoJAFERLE6MxLrwIzgMLV97AExgnFINoAHGpx/MY3gQf3aLhCH7S/Kr6Y4NU2OyeZZmFlVehVVS2nFfLyuJR8lLtF6xzGnLk6aIU3AKvtVKijQ7wNjzUWUvdUH10qYl2UYR6hD3VJfOsk3agWC7vOblreADe4mMq9/SJ4Xtq83OlZz7DBwfkJCaagiI0j7Mxe/j0DolEVNgOFjnqa8q0kSYa8rjqaUzUIz9im5WZHuBDes6ZltJxi3Y08+3+O7TExAafL5HfPPjLe9l/WPCBOt+7YG+BH1pu' '-bridge_url' '172.17.220.8:32799' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_v2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_v2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/fpv_vcd2.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_v2/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Tri}
set_per_property_time_limit 90s
prove -property {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0}
visualize -violation -property {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0} -new_window
visualize -save_vcd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/GBIND_LEMMA_0.vcd
