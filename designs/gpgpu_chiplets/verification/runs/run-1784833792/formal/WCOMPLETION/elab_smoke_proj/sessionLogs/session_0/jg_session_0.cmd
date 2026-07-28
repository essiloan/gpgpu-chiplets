# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 04:17:32 CST
# hostname  : Practical_Training.(none)
# pid       : 2399791
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40145' '-style' 'windows' '-exitonerror' '-data' 'AAACWXic3ZDZSsNQFEVXBVHEh/5IFQeohT4pPgiOIPQxdDA1NR1Ian3UTxS/wD+J6yZUzS/0hJO79z7jvbC27ntRFBVsfK+1BnULfKuuPHzUTtj+C+7ou7SIWbAS74sH9Fky5FnelM+YE/GmmqjDntqCTHUi++LQzDlTnkQ5Z/7PzR3IU/HIM7dybJ9cPrY2+Ks9w4xEnJqzLKMrUaYW68Nyj8TeMyOZFVWHCrU4ou20U/3Er02HY6Ox+Znb9MvpPS6444Z7rrnkkSvZrXrYLewY2XFqxYtK9O9W4U3CG6Tiz4254cHvnbQfWj5ciQ==' '-bridge_url' '172.17.220.8:37763' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/elab_smoke_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/elab_smoke_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/elab_smoke.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/elab_smoke_proj/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
puts "ELABSMOKE_OK_WCOMPLETION"
exit -force
