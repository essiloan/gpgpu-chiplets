# fpv.tcl -- WCOMPLETION partition, RTL-C-0020 (run-1784633805, formal lane).
# Normalization: `default_nettype none -> wire (1-line each; same precedent as
# RTL-C-0009 round run-1784211569; parser_normalize.diff in formal/).
# Bound to RTL-C-0020 dram_stack_controller.sv (working tree) + M15 b6e64603
# (unchanged) AUTHORIZED control-equivalent storage-data abstraction.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary
report -results
exit
