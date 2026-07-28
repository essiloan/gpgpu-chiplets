# WCOMPLETION Batch A: canonical must-prove DRAM_WRITE_COMPLETION_NO_COLLISION
# (= P1_WRITE_COMPLETION_SOURCE) + base properties. Per-property 120s.
# The per-index generate loops are NOT proved in this batch (see batchB).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
# Prove ONLY the base (non-indexed) properties — leave the generate-loop
# properties for batchB. Use prove -property for each.
prove -property {wp_wcompletion_fpv_top.P1_WRITE_COMPLETION_SOURCE}
prove -property {wp_wcompletion_fpv_top.P3_COMMIT_BOUNDARY}
prove -property {wp_wcompletion_fpv_top.P3_ENABLED_PROGRESS}
prove -property {wp_wcompletion_fpv_top.P4_CREDIT_CONSERVATION}
prove -property {wp_wcompletion_fpv_top.A_NO_MW2_COLLISION}
prove -property {wp_wcompletion_fpv_top.A_NO_MW4_DUEFULL}
prove -property {wp_wcompletion_fpv_top.P_ALLOC_NO_LIVE_REUSE}
prove -property {wp_wcompletion_fpv_top.P_ALLOC_GHOST_BIND}
prove -property {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM}
prove -property {wp_wcompletion_fpv_top.P_SCHED_DUE_PRESERVE_0}
prove -property {wp_wcompletion_fpv_top.P_SCHED_SINGLE_EMIT_01}
prove -property {wp_wcompletion_fpv_top.P_SCHED_SINGLE_EMIT_23}
prove -property {wp_wcompletion_fpv_top.P_SCHED_SINGLE_EMIT}
prove -property {wp_wcompletion_fpv_top.P_SCHED_NO_DROP_SOLO}
prove -property {wp_wcompletion_fpv_top.P_SCHED_NO_DUP}
prove -property {wp_wcompletion_fpv_top.P_SCHED_RR_ADVANCES}
prove -property {wp_wcompletion_fpv_top.P_SCHED_BOUND}
# Covers too
prove -property {wp_wcompletion_fpv_top.COV_WRITE_DISPATCH}
prove -property {wp_wcompletion_fpv_top.COV_WRITE_DUE}
prove -property {wp_wcompletion_fpv_top.COV_B_ENQUEUE}
prove -property {wp_wcompletion_fpv_top.COVER_MW2_COLLISION}
prove -property {wp_wcompletion_fpv_top.COVER_MW4_DUEFULL}
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/logs/batchA_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCOMPLETION/logs/batchA_results.txt
exit -force
