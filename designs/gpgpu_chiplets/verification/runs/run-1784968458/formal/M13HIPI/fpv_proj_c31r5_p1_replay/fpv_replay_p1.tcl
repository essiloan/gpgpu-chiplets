analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/src/fpv_m13_top.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/fpv_m13_replay_top.sv
elaborate -top fpv_m13_replay_top
clock u_harness.clk_hipi
clock u_harness.clk_sys
reset -expression {!u_harness.rst_hipi_n} -expression {!u_harness.rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 60s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/replay_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/replay_results.txt
exit -force
