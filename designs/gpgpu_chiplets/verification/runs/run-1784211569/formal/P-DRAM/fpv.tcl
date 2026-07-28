# fpv.tcl — P-DRAM partition, RTL-C-0009, iteration 3 (run-1784211569)
#
# Normalization: default_nettype none -> wire (1-line each file; functionally identical).
# Provenance: normalize.diff in this dir; Verilator-clean elab verified.
# No abstraction: bbox PROHIBITED this iteration (coordinator §10.5 policy).
# Timeout: none at runner level; per-property budget = 7200s each (2h/property).
#
# Clock/Reset (from compiled contract, never guessed):
#   clock  : clk_mem
#   reset  : !rst_mem_n  (async active-low)
#
# Must-prove: P_DRAM_INIT_PROGRESS, P_READY_STABLE
# Cover (reachability/non-vacuity): COV_M14_REACHED_READY, COV_M15_REACHED_READY,
#   COV_M15_OVERDUE_NONZERO_IN_READY, COV_M14_REACHED_FAILED, COV_M14_TEMP_CRIT_ESCALATION

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_per_property_time_limit 7200s
prove -all
report -summary
report -results
exit
