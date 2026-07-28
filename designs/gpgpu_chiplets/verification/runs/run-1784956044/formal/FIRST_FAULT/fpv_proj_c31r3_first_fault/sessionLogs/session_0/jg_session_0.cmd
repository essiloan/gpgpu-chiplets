# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 13:51:18 CST
# hostname  : Practical_Training.(none)
# pid       : 3566470
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:45385' '-style' 'windows' '-exitonerror' '-data' 'AAACYXic1ZHNasJAFIWPhaIUF30Rq6VaK7ipC0FwY63rEK2xkWhkEnWpz+aTdNm3iN9M1JJH6MCdOef+nXsZ6Xq6hyzLclj6ufpKKh7L74qe0bHwSvd/wTJWUU2BNtqBq+CpfKWa6Rv+CF8rlqc93hB/nm/jEfikOnmxVpqDEr1x98icwiPwF29C3YIuCXyBjrUtHa1CCI7ISV10BzL4AmzmpgjpvSZiqMg75KimZ7VRa6qjll7VADWJBuQbpvGdel8DfWisT9T6etdEQ3D9su3TbYsH+m2oi7WE/f7jnbzbHnaWFzoabs+pG7RSh330IveXnDOiAV3u' '-bridge_url' '172.17.220.8:43061' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/fpv_proj_c31r3_first_fault/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/fpv_proj_c31r3_first_fault/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/fpv_proj_c31r3_first_fault/.tmp/.postCmds.tcl'
# fpv.tcl -- FIRST_FAULT partition on RTL-C-0031 canonical bytes (run-1784956044).
# Bound to RTL-C-0030 m01_first_fault_aggregator (faithful FPV model of inline
# aggregator at gpgpu_chiplet_top.sv:1110-1296). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/src/wp_first_fault_fpv_top.sv
elaborate -top wp_first_fault_fpv_top
clock clk_sys
reset -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIRST_FAULT/logs/fpv_results.txt
exit -force
