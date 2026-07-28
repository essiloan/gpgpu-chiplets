# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 04:17:33 CST
# hostname  : Practical_Training.(none)
# pid       : 2399789
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38671' '-style' 'windows' '-exitonerror' '-data' 'AAACQXic1ZDLDsFQFEU3iRAx8COIR4LEiLEBE8PGq1WqldZjyMeJ7/AntW4bj36C05zevfd53HOu9LbBNY7jFOaeby2nrBmezyqTW+aUCt9gES+pJlsHncEV8EJzHbXUBl6F+wpk6YLqoktltINC1C3soQaZgfZagyL1+A/JXcA98IozotKhTwR3qDV+oqe5wwV75ByT6BkUotn4MpnDpbdPJKQi7ZCimprqclsHb/N11VeLqE1+yDTz5PaZRhprSm4jmcfMZdFlT9YOxfrZxLyD2dsD3/96q/pnD+wF6YNYow==' '-bridge_url' '172.17.220.8:36637' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/elab_smoke_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/elab_smoke_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/elab_smoke.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/elab_smoke_proj/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
puts "ELABSMOKE_OK_WCMR1"
exit -force
