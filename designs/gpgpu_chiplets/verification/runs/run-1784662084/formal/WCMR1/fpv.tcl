# fpv.tcl -- WCMR1 partition: RTL-C-0021 compiled with -define MUTATION_MR1_TAG_INDEX (attempt 2).
# Single mutation: dispatch_lat_idx = tag_q[...] (aliased to incoming tag) instead of lat_free_index (allocator).
# Adjudicate ONE of: distinguishing cex (mutation caught) / PROVEN (equivalent) / OPEN (undetermined).
# Per-property 60s (matches prior RTL-C-0020 partition; shallow cex would surface fast).
analyze -sv09 -define MUTATION_MR1_TAG_INDEX /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
prove -property {wp_wcmr1_fpv_top.P_ALLOC_NO_LIVE_REUSE}
prove -property {wp_wcmr1_fpv_top.P_ALLOC_GHOST_BIND}
prove -property {wp_wcmr1_fpv_top.P_ALLOC_SINGLE_ARM}
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/logs/fpv_results.txt
exit -force
