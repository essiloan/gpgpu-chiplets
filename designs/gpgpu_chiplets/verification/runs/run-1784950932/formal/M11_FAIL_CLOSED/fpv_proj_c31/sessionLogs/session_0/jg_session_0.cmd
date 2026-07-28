# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:46:36 CST
# hostname  : Practical_Training.(none)
# pid       : 4127627
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34763' '-style' 'windows' '-exitonerror' '-data' 'AAACVXic3ZDdSgJRFIU/Aymii17ESopS8KZfCIqQHkDUGp2YVGbMLuv5uu4BepPpO2fQmFfowD5n7bXX/juwPr2Psiwr2PhZcw3qJ/hbdab/WXuh+Rfc1nZokbBgJd4TjxiyZMxUf19/xpwB77KpPOzKLchlX/S+OVQ555VnUUHH+0LtSD8TP/kWZk6sU+hPzA32Zs3QIxVnapYxuhLlcok2jnOk1p4Zyc2oKlSoRZszu53Q5SiiDqdGE/W50wxj93tVbTvdcM4td6JL7wceueYqqsPeg80+YaZjM6pfCb+Qib/+wY4Hm208v9t5Wg8=' '-bridge_url' '172.17.220.8:42987' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- M11_FAIL_CLOSED partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 hipi_endpoint.sv (M11). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/normalized/hipi_endpoint.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/src/wp_m11_fpv_top.sv
elaborate -top wp_m11_fpv_top
clock clk_hipi
reset -expression {!rst_hipi_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M11_FAIL_CLOSED/logs/fpv_results.txt
exit -force
