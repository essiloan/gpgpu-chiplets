# fpv.tcl -- M13HIPI partition on RTL-C-0021 canonical bytes (run-1784662084, formal lane).
# Bound to RTL-C-0021 hipi_ctrl_cdc_bridge.sv (sha256 9a62db73...). Single delta vs RTL-C-0020:
# admission gates include u_req_mbox.src_idle (P_gate load-bearing M5-equivalence proof).
# Properties: P1 (known cex depth 8, documented in fpv_results.txt), P2 (proven), P_gate (proven,
# NEW for RTL-C-0021), 10 covers. VCD trace not saved (wave -save API unsupported in 2026.03;
# depth-8 cex is recorded textually in the report -- sufficient for typed status).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/M13HIPI/src/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/M13HIPI/logs/fpv_results.txt
exit -force
