# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:53:46 CST
# hostname  : Practical_Training.(none)
# pid       : 192049
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:43795' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZHNasJAFIWPgrSIC1/ESvGnFdy0UEFwoxuXQW2TRqKRidWlPpiP0kXfJH4z4w95hE6Y3HPuz7n3MtL19A95nntY+rv6Sioey8tFz/hYsFLlHnzgPqqhUBvtwDXwXDNttdA3vA5fK1WgPd4Yv8+38QR8UpO8VCt9gTK98n8ncw5PwJ/YjLoIlQwe0cfeHxRthxickLN10R3I4Au5CzdFjPaaiKHCK3jU0LNe6NZWT11nO653SL5hmpnrPtBQE31oqjeN+JqXPZ9u81dR2lCRagn7/ZfbBLcN7BQttAwKgetrmGHv6hP/4GcTy1qO' '-bridge_url' '172.17.220.8:43425' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r4_firewall/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r4_firewall/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r4_firewall/.tmp/.postCmds.tcl'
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
