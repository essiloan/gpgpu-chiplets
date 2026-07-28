# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 13:53:56 CST
# hostname  : Practical_Training.(none)
# pid       : 3582079
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:43045' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZFNagJBEIWfQlDERS5iNPgP2URIIOAmblwOajI6MnGkx+gyOZhHceFNxq+7/WGOYA/V/V79vKpipMt5+cuyzMPC8eIrKH8sL+Y9n/+5V3q4BUtYWTWFWmsLroKnmmijmRbwR/hKiQLt8Eb4fb6Nx+C96uQl+tE3KFWPe0DmFB6Dv3hT6uaopPA5faz9omg7ROCYnI2LbkEGX4jN3BQR2isihgqv4FFNz+rSraW+2uqoAWoRDck3TDNx3d/1oZHeNNarhnz1855P1/krKK2pSLSEHe5ym+C6gZ2iiZbhDlxfwww7Vx/7H34CAZZadQ==' '-bridge_url' '172.17.220.8:39553' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/fpv_proj_c31r3_firewall/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/fpv_proj_c31r3_firewall/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/fpv_proj_c31r3_firewall/.tmp/.postCmds.tcl'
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
