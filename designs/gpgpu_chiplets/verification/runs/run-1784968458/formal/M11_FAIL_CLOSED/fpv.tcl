# fpv.tcl -- M11_FAIL_CLOSED partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 hipi_endpoint.sv (M11). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/normalized/hipi_endpoint.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/src/wp_m11_fpv_top.sv
elaborate -top wp_m11_fpv_top
clock clk_hipi
reset -expression {!rst_hipi_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/logs/fpv_results.txt
exit -force
