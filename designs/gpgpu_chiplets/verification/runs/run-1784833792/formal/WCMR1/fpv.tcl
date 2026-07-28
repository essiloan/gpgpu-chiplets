# fpv.tcl -- WCMR1 partition on RTL-C-0030 canonical bytes (run-1784833792, formal lane).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + dram_stack_blackbox.sv (b6e64603)
# + AUTHORIZED control-equivalent storage-data M15 abstraction. Per-property time limit 60s.
# Targeted prove of the MR1-relevant must-proves:
#   P_ALLOC_NO_LIVE_REUSE (MR1 task — read-path free-index reuse soundness)
#   P_ALLOC_GHOST_BIND    (per-index bit<->ghost membership lemma — G_BIND carry)
#   P_ALLOC_SINGLE_ARM    (at-most-one dispatch)
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
prove -property {wp_wcmr1_fpv_top.P_ALLOC_NO_LIVE_REUSE}
prove -property {wp_wcmr1_fpv_top.P_ALLOC_GHOST_BIND}
prove -property {wp_wcmr1_fpv_top.P_ALLOC_SINGLE_ARM}
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/logs/fpv_results.txt
exit -force
