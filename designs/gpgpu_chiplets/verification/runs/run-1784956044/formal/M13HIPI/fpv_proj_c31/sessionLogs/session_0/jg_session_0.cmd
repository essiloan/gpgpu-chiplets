# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:46:13 CST
# hostname  : Practical_Training.(none)
# pid       : 4125798
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34649' '-style' 'windows' '-exitonerror' '-data' 'AAACNXic1ZBJCsJQEERLQRRx4UXiQMQBXLnShaAnkDhEI1FD4rDUc7n2IN4kvp84kCPY0PnV1dVTpI/1r3EcpzD3/HA5Zc3E+SwzvWVeqfBLFvGSLLkKdAZXwHM5OmqhDXGVeK+DZrrAevBSGS5QCLsleqiO8qCdVqBIXb4DtHNiH7zkjahc0yciXlNr/ERPM8MD+2iOSfYMCuFcfJHs4dF7TyakIu2QIktNdZjWUk+NBHXVJuuiD9nGSaaPUdkaaqQJXn/fOfvub3aw0aR/wVztg+9/eFPtuz32AvzgVR8=' '-bridge_url' '172.17.220.8:33189' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- M13HIPI partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Per-property 120s.
# Carries P_gate_admission_req_mailbox_ready (M5-equivalence proof) + P2.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/M13HIPI/logs/fpv_results.txt
exit -force
