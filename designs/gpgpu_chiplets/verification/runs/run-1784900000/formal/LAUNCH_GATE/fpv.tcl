# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 gpgpu_subsystem_wrapper.sv (M08 launch doorbell).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
