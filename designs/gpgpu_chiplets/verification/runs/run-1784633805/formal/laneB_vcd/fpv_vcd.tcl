# Lane-B VCD regeneration — RTL-C-0020 exact bytes, legal reset, original assumptions.
# Proves ONLY the 2 falsified props + their 2 sibling invariants, then dumps a REAL
# VCD for each falsified property's counterexample. NO -worker_thread, NO fresh clear.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info

# focus: disable everything, then re-enable only the 4 target properties
assert -disable *
assert -enable {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM}
assert -enable {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0}
assert -enable {wp_wcompletion_fpv_top.P_ALLOC_GHOST_BIND}
assert -enable {wp_wcompletion_fpv_top.P_ALLOC_NO_LIVE_REUSE}

set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary
report -results

# ---- REAL VCD export for each falsified property ----
visualize -violation -property {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM} -new_window
visualize -save_vcd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/P_ALLOC_SINGLE_ARM.vcd
visualize -violation -property {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0} -new_window
visualize -save_vcd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/GBIND_LEMMA_0.vcd
exit
