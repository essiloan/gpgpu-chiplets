# fpv.tcl -- WCOMPLETION partition on RTL-C-0021 canonical bytes (run-1784662084, formal lane, attempt 2).
# Bound to RTL-C-0021 dram_stack_controller.sv (sha256 abbb8ad6...; byte-identical to RTL-C-0020)
# + dram_stack_blackbox.sv (b6e64603) + AUTHORIZED control-equivalent storage-data M15 abstraction.
# Per-property time limit 120s. The 924-property set includes 12 must_prove; 4 of those (P_SCHED_SINGLE_EMIT,
# P4_CREDIT_CONSERVATION, A_NO_MW2_COLLISION, A_NO_MW4_DUEFULL) are OPEN debt expected undetermined to depth ~85.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/logs/fpv_results.txt
exit -force
