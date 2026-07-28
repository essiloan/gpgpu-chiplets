# fpv.tcl -- WCMR1 partition: RTL-C-0020 compiled with MUTATION_MR1_TAG_INDEX (run-1784633805).
# Purpose: prove P_ALLOC_NO_LIVE_REUSE against the MR1-mutated dispatch_lat_idx. If MR1
# is NON-EQUIVALENT (aliased two in-flight commands), P_ALLOC_NO_LIVE_REUSE FALSIFIES
# and produces a distinguishing trace.
analyze -sv09 -define MUTATION_MR1_TAG_INDEX /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
# Only need to prove P_ALLOC_NO_LIVE_REUSE (the property MR1 is designed to break) +
# P_ALLOC_GHOST_BIND (sanity — should hold for both forms since allocator unchanged).
prove -property {wp_wcmr1_fpv_top.P_ALLOC_NO_LIVE_REUSE}
prove -property {wp_wcmr1_fpv_top.P_ALLOC_GHOST_BIND}
prove -property {wp_wcmr1_fpv_top.P_ALLOC_SINGLE_ARM}
report -summary
report -results
exit
