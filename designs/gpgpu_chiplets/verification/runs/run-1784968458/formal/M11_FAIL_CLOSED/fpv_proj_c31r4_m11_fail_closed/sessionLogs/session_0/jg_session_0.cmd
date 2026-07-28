# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:54:19 CST
# hostname  : Practical_Training.(none)
# pid       : 197290
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34841' '-style' 'windows' '-exitonerror' '-data' 'AAACeXic3ZJbagJBEEWvQlAkH25ERaKJAX98QiBBxAUMPjI60joy4+MzWV9WkWXkb3K6Gw2zhTR0162qW7eqmJGup/uRZZmHhe9rrKD8sX4xH5l+5qx095csccuqKdRBZ/A9eKG5jlpqg1/F3ytWoAvRiLjn27wBf6kBL9ZO76BUHd4+zAW+Aa+wKXVrVFL8NX3sPaFoO0RgA+fosmdQQizkLt0UEdp7MgkVXsGjmpp6oltLz3p0tu16h/ATppm77m+wmnQaq6cXvYIGvBPNNNLQse3W9ds2FXQP1Mfa4v38g92C2z52pgcqEvQCVHx16L6qcVkDL2XKlf81fgEKM2Df' '-bridge_url' '172.17.220.8:37563' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/fpv_proj_c31r4_m11_fail_closed/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/fpv_proj_c31r4_m11_fail_closed/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/fpv_proj_c31r4_m11_fail_closed/.tmp/.postCmds.tcl'
# fpv.tcl -- M11_FAIL_CLOSED partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 hipi_endpoint.sv (M11). Per-property time limit 90s.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/normalized/hipi_endpoint.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/src/wp_m11_fpv_top.sv
elaborate -top wp_m11_fpv_top
clock clk_hipi
reset -expression {!rst_hipi_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M11_FAIL_CLOSED/logs/fpv_results.txt
exit -force
