# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 13:53:57 CST
# hostname  : Practical_Training.(none)
# pid       : 3582094
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:42983' '-style' 'windows' '-exitonerror' '-data' 'AAACeXic3ZJdTsJAFIUPJgZjeHAjBQmomPiiAgmJhBAW0PDXWjNS0gI+yvpYhcvwrX4zEzDdApPcmXPvOfcvrXQ8T99FUXhY+TnGKiof61+UI+N96ZUu/8kqdqVAkdbagWvgmabaaK53/Bv8lVKF+iKaEPd6yxvwQQ10qT61BOXqcL+gnOEb8II3Jy+mSo4f08faloq2QwI2aDaO3YEyYhE2d1Mk1F7BZGT4Ch4FauqBbm096k73ugW1YSP0GdNMXfchqiad+nrWQG+gV+6RJuqp69R26/ppm2vqrslP9YH3ewa7had97EwtMjLukCo+O3Jf1TjWoMuZcuF/jT/0mWDG' '-bridge_url' '172.17.220.8:41589' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/fpv_proj_c31r3_m11_fail_closed/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/fpv_proj_c31r3_m11_fail_closed/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/fpv_proj_c31r3_m11_fail_closed/.tmp/.postCmds.tcl'
# fpv.tcl -- M11_FAIL_CLOSED partition on RTL-C-0031 canonical bytes (run-1784956044).
# Bound to RTL-C-0030 hipi_endpoint.sv (M11). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/normalized/hipi_endpoint.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/src/wp_m11_fpv_top.sv
elaborate -top wp_m11_fpv_top
clock clk_hipi
reset -expression {!rst_hipi_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M11_FAIL_CLOSED/logs/fpv_results.txt
exit -force
