# fpv_capture_retry.tcl — focused single-property retry for assert_m14_metadata_capture_D001
# Partition: P-DRAM / RTL-C-0012 / run-1784311272
# flow_id: VERIF-gpgpu_chiplets-1784311272
#
# Context: main FPV run (run-1784311272/jg_proj) proved 80/81 assertions.
# The single undetermined property is assert_m14_metadata_capture_D001.
# The N engine stopped at 3.87s (too shallow). Hp was killed by SIGTERM at depth 3
# after ~2286s. This focused run isolates the single property to give Hp full budget.
#
# Clock/Reset (from compiled contract, never guessed):
#   clock : clk_mem
#   reset : !rst_mem_n  (async active-low)
#
# Engine: Hp N Tri  — same as main run; Hp k-induction expected to close this.
# Per-property timeout: 7200s

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 7200s
prove -property {wp_dram_fpv_top.assert_m14_metadata_capture_D001}
report -summary
report -results
exit
