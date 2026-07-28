# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0031 canonical bytes (run-1784968458 / C31-R4).
# Bound to RTL-C-0031 gpgpu_subsystem_wrapper.sv (M08 launch doorbell). Canonical sha 57b495c7
# (normalized sha e796390a after nettype-normalization). The src/wp_launch_gate_fpv_top.sv has
# the $past-sampling repair (lines 142-153) which addresses the prior C30 b=3 CEX root cause
# (db_fire_sys is NBA-registered, gating must be sampled at $past 1).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
