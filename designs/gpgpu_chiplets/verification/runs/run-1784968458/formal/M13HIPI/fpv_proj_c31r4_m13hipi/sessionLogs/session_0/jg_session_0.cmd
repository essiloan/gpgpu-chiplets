# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:54:19 CST
# hostname  : Practical_Training.(none)
# pid       : 197262
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38125' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZFNisJAEIVfBHEYXHgRFXFmdGBWrnQh6AmCf9FINJJEXeq5PIlLb5L5utsfcgQbKv1e1auq10R6nL9TnucOerdHzlPxGF4qZsbnwi2VX8UK8aG6Au10AFfBU02UaaYVvAbfKpavI9mQvNObegS+qIku1kYLUKou3x7KKTwCz7lT+pZMSeFL9pjYM9FsCMERmsxWD6CEXEDMrIuQ2VsqCR1ugkN1tdRh25d+9WPvb7s7QJ/gZmK3D1G11ddAI6J5f2Xj6f6TOTv0sdaw6xu+xX/6Nx7aaBL6fbqM2nkK3a/+B7lfWLc=' '-bridge_url' '172.17.220.8:45311' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r4_m13hipi/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r4_m13hipi/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r4_m13hipi/.tmp/.postCmds.tcl'
# fpv.tcl -- M13HIPI partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Per-property 120s.
# Carries P_gate_admission_req_mailbox_ready (M5-equivalence proof) + P2.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/logs/fpv_results.txt
exit -force
