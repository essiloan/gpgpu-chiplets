# fpv.tcl -- M13HIPI partition on RTL-C-0030 canonical bytes (run-1784833792, formal lane).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Two clocks (clk_hipi + clk_sys),
# two resets. Per-property time limit 120s.
# Must-proves: P2_no_admit_during_inflight, P_gate_admission_req_mailbox_ready.
# P1_one_req_per_roundtrip: prior C21 had a depth-8 cex documented (not must_prove).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/src/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/logs/fpv_results.txt
exit -force
