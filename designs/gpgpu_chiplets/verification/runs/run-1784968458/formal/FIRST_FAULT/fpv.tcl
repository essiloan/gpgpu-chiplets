# fpv.tcl -- FIRST_FAULT partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 m01_first_fault_aggregator (faithful FPV model of inline
# aggregator at gpgpu_chiplet_top.sv:1110-1296). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/src/wp_first_fault_fpv_top.sv
elaborate -top wp_first_fault_fpv_top
clock clk_sys
reset -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIRST_FAULT/logs/fpv_results.txt
exit -force
