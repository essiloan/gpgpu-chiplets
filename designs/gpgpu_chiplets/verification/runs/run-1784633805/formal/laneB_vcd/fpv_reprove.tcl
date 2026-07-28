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
report -summary
report -results
exit
