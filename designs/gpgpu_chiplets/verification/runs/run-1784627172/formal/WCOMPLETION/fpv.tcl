# fpv.tcl -- WCOMPLETION partition, RTL-C-0019 RE-BIND (run-1784627172, lane B).
# Normalization: `default_nettype none -> wire (1-line each; same precedent as RTL-C-0009
# round run-1784211569; provenance: normalized/normalize.diff; functionally identical).
# Bound to the SEALED RTL-C-0019 dram_stack_controller.sv (src sha 2443ba09) and the
# RTL-C-0019 re-derived M15 abstraction (Stage-A/Stage-B scheduler preserved bit-identical).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary
report -results
exit
