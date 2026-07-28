# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:25 CST
# hostname  : Practical_Training.(none)
# pid       : 601049
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41979' '-style' 'windows' '-exitonerror' '-data' 'AAACWXic3ZBNSgNBEIW/CEERF14kxhghBtz4C4Ii4gFCEk0cmWTCTIxLPZ8ncOlNxq9nzMhcIdV096tXr6q6GtZ2+pHneQkbP2uuQd2Cv1VnHj5rNzT/g9vuHVpMWLAS74lHDFky5kV/X39OwoB32UgeduUWpLKvet+0VSbMeBZlnHieqx3px+In78zMqXUy/am5Yb9ZM/SIxLGaZRFdiVK5iXtcvCOy9txIakZZoUQtOvTsdkyfw2q1zUxUzMwN3e9Udex0zRk33IouPO955IrLQh3mHlTzhDd1rZNy9Pcz4Sdi8dcGzHlQTaP9AhusWnw=' '-bridge_url' '172.17.220.8:40639' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- M11_FAIL_CLOSED partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 hipi_endpoint.sv (M11). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/normalized/hipi_endpoint.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/src/wp_m11_fpv_top.sv
elaborate -top wp_m11_fpv_top
clock clk_hipi
reset -expression {!rst_hipi_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/M11_FAIL_CLOSED/logs/fpv_results.txt
exit -force
