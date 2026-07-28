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
prove -property {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM}
visualize -violation -property {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM} -new_window
visualize -save_vcd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/P_ALLOC_SINGLE_ARM.vcd
report -results
exit
