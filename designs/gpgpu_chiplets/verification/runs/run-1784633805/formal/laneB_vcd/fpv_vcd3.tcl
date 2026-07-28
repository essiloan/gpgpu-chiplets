# Lane-B VCD deck v3 — Tri-only, per-property, with REAL VCD dump via prove -dump_trace.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Tri}
set_per_property_time_limit 90s
prove -property {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0} \
  -dump_trace -dump_trace_type vcd \
  -dump_trace_dir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/gbind
prove -property {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM} \
  -dump_trace -dump_trace_type vcd \
  -dump_trace_dir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/single_arm
report -results
exit
