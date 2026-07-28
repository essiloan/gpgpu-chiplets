analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/wp_firewall_sep_replay_top.sv
elaborate -top wp_firewall_sep_replay_top
clock u_harness.clk_mem
reset -expression {!u_harness.rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 60s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/replay_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/replay_results.txt
exit -force
