# fpv_mutation.tcl — MUTATION TEST for P-DRAM partition (RTL-C-0009, run-1784211569)
#
# MUTATION: dram_stack_blackbox_mutant.sv has BS_READY/BS_DEGRADED guard removed
# so refresh_overdue_count_q increments unconditionally (also during BS_INIT/BS_RESET).
# Expected: P_DRAM_INIT_PROGRESS FALSIFIED (CEX produced).
# This proves the property has teeth — if the guard is missing, the property fires.
#
# Short timeout per property: 600s (mutation test needs CEX only, not full proof)

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/dram_stack_blackbox_mutant.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_per_property_time_limit 600s
prove -all
report -summary
report -results
exit
