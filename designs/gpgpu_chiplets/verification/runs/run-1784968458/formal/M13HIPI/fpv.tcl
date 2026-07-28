# fpv.tcl -- M13HIPI partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Per-property 120s.
# Carries P_gate_admission_req_mailbox_ready (M5-equivalence proof) + P2.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/logs/fpv_results.txt
exit -force
