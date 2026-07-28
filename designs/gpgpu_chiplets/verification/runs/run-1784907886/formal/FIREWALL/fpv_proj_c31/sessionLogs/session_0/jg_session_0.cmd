# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:56:05 CST
# hostname  : Practical_Training.(none)
# pid       : 4180021
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:46573' '-style' 'windows' '-exitonerror' '-data' 'AAACOXic1ZBLTsJQGIU/TIjGMHAjiAaDkDDBRBMTJzphSAAtlpRHWsShLsyx63An9bstYLoE/+b2nnP+94W99T/yPC9h7Wev1aha4EdV5fGzckP9z3nsOaFJxJqtuCGeMGbDlFf5mXzJihHvqrE6nKqtSVXnsm9aRq5Y8CLK6Pq/MXYiT8TP3pmZM+tk8pm54bxZM/SIxYkxm8K7FaVqkWdazBFbe6knNaOsUKIml1zb7YoeFwXq0tEbGZ86zbjofsc9T9wyZMCDX2u36eiwQZiiba3yHcLeifjrX251fphf+wWCbFYZ' '-bridge_url' '172.17.220.8:41829' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- FIREWALL partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 axi_mem_fabric_2m1s.sv (M10 enforcement point).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/logs/fpv_results.txt
exit -force
