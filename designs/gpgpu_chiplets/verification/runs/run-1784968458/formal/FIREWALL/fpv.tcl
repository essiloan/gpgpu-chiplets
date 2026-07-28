# fpv.tcl -- FIREWALL partition on RTL-C-0031 canonical bytes (run-1784968458 / C31-R4).
# Bound to RTL-C-0031 axi_mem_fabric_2m1s.sv (M10 enforcement point).
# C31-R4: 3 second-order CEX properties repaired (DENIED_REQUEST_TERMINATION NBA timing,
#         LEGAL_REQUEST_PROGRESS grant sampling, STALE_EPOCH_REJECTION_PRIORITY op-precedence
#         split into M0/M1).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/logs/fpv_results.txt
exit -force
