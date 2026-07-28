# fpv_mutA.tcl — negative mutation M-A: abstract M15 with refresh-freeze guard REMOVED.
# Expected: P_DRAM_INIT_PROGRESS FALSIFIED (CEX). Short limit — CEX only.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/dram_stack_blackbox_abs_mutA.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/wp_dram_fpv_mutA_top.sv
elaborate -top wp_dram_fpv_mutA_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_per_property_time_limit 600s
prove -all
report -summary
report -results
exit
