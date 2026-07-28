# WCMR1 single batch: P_ALLOC_NO_LIVE_REUSE (canonical must-prove) + 3 supporting.
# Per-property 120s. Engine Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/logs/batch_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/logs/batch_results.txt
exit -force
