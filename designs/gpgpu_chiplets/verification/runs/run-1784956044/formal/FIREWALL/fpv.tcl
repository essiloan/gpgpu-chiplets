# fpv.tcl -- FIREWALL partition on RTL-C-0031 canonical bytes (run-1784956044).
# Bound to RTL-C-0030 axi_mem_fabric_2m1s.sv (M10 enforcement point).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/logs/fpv_results.txt
exit -force
