# fpv.tcl -- WCOMPLETION partition on RTL-C-0030 canonical bytes (run-1784833792, formal lane).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + dram_stack_blackbox.sv (b6e64603)
# + AUTHORIZED control-equivalent storage-data M15 abstraction (cut store_q data/check only;
# soundness: abs_rdata_free/abs_rcheck_free are UNCONSTRAINED inputs => conservative
# over-approximation). Induction steering {Hp N Tri} to beat the 4094 INIT depth wall.
# Per-property time limit 120s; prove -all.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/logs/fpv_results.txt
exit -force
