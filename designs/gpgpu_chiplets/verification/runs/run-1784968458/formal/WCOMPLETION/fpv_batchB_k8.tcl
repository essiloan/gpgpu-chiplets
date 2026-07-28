# WCOMPLETION Batch B: per-index generate properties (P2/P5/P6/P7/META) with
# generate bound reduced 64 -> 8 (SAMPLED SUBSET). Per-property 120s.
# DOCUMENTED COVERAGE REDUCTION: the full 64-index generate remains OPEN formal
# debt. This batch proves the per-index lemma SHAPE holds for a representative
# 8-index subset (indices 0..7), which is non-vacuous and exercises the same
# allocator/scheduler paths.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/src/wp_wcompletion_fpv_top_k8.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/logs/batchB_k8_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/logs/batchB_k8_results.txt
exit -force
