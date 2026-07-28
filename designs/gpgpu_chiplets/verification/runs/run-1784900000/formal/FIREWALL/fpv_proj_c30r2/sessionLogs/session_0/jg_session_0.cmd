# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:40 CST
# hostname  : Practical_Training.(none)
# pid       : 602426
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41523' '-style' 'windows' '-exitonerror' '-data' 'AAACPXic1ZBNTsJQFIU/TIzGOHAjWFETNWGCiSYmTmTikAAK1hRKWoQhLswVsAp2Ur9HoaZL8L68vnPPvef+FPbWXhVFUcLGZs81qFvwD+rMy3fthcO/4JH3mCYjZizEp+IBfeYM+dA/05+S0mMpG8vDidyMTPZTb01kZsqEd1HOrd97cwf6ifjNN1c5tk6uP1Yb7pc1Q49YnJgz30YXokxu5B1u54itPTWSqSgrlKhJixu7XXPHRXUilakZE7Wh+yNPdHnglQ7Pnmi3aa/aIExxpTLjcvcvwu6J+OdfbnZeza/9ArYMVoY=' '-bridge_url' '172.17.220.8:41661' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- FIREWALL partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 axi_mem_fabric_2m1s.sv (M10 enforcement point).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/src/wp_firewall_fpv_top.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/FIREWALL/logs/fpv_results.txt
exit -force
