# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0031 canonical bytes (run-1784956044).
# Bound to RTL-C-0031 gpgpu_subsystem_wrapper.sv (M08 launch doorbell). C31 fix: db_wg_id is
# listed LAST in db_bundle_sys so it occupies db[31:0], matching the LSB-first unpacker.
# The stale C30 order (db_wg_id FIRST = MSB end) was the wg_id packing defect; the 2 prior CEX
# at bound 3 (engine N) ran against those stale C30 bytes and are INVALID for RTL-C-0031.
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
