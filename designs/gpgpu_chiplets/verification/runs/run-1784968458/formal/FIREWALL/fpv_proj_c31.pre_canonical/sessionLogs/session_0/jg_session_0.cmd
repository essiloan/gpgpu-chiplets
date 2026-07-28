# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:54:29 CST
# hostname  : Practical_Training.(none)
# pid       : 4170078
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38627' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZBLSsNQGIW/CqKIAzdSqyjaghMFhYITnTgsbW3aSPrgptahXZ0jF+FO4neTtpIl+Iebe8753xe2dvNZFEUFGz9brUHdIt+rK0/r2g37f84DzyFNEhasxMfiAX2WDJnIT+Qz5vT4UE3V4UhtQVB9k33RMnLOlJEop+3/ztiBPBO/eudmjq2Ty8fmxvNuzdgjFWfGLEvvShTUEs+wnCO19kxPMKOqUKEm51zb7ZIOZyVqc6U3MT44Tb/s/kCXZ+554ZZHv9Zm095ugzjFhbWqd4h7Z+Lvf7rVxIjgdLHDiNPdPtovIZxZaQ==' '-bridge_url' '172.17.220.8:42413' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_hardtie.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.postCmds.tcl'
# FIREWALL ghost-artifact diagnostic: policy-stable variant.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/logs/hardtie_summary.txt
exit -force
