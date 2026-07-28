# fpv_mutB.tcl — negative mutation M-B: M14 with a spurious READY->FAILED transition.
# Expected: P_READY_STABLE FALSIFIED (CEX). Short limit — CEX only.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/dram_stack_controller_mutB.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/wp_dram_fpv_mutB_top.sv
elaborate -top wp_dram_fpv_mutB_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_per_property_time_limit 600s
prove -all
report -summary
report -results
exit
