# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 13:51:29 CST
# hostname  : Practical_Training.(none)
# pid       : 3567317
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:42533' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZFBbsIwEEV/kBAIdcFFQqigLUisWJVFpXKCCAJJU4UEJZAu6bl6ki57k/AcF1COgKWx/5/5nvmWpcuanaqqstD5u+QcNZfhrWZm+d04pfat2CG6chVqrxL8AF5rpYMCfcD78FSZfH2Rjclbvakn4B956DLttAUVmrDPUa7hCXjDWXAvoksBj5hj4khHMyEGJ2gOdbUE5eRCIqhdxPROqeTcsB0scvWoF6aNNdWTnjUEjamG6HPcrOrpb6hGetVC74T3/8rB1X2PPnv0mT5hv3f4Fv/q33gYocnZfW4ZtfUU268+A6ekWJ4=' '-bridge_url' '172.17.220.8:35299' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/fpv_proj_c31r3_m13hipi/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/fpv_proj_c31r3_m13hipi/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/fpv_proj_c31r3_m13hipi/.tmp/.postCmds.tcl'
# fpv.tcl -- M13HIPI partition on RTL-C-0031 canonical bytes (run-1784956044).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Per-property 120s.
# Carries P_gate_admission_req_mailbox_ready (M5-equivalence proof) + P2.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/M13HIPI/logs/fpv_results.txt
exit -force
