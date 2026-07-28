# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 18:10:32 CST
# hostname  : Practical_Training.(none)
# pid       : 565983
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:44323' '-style' 'windows' '-exitonerror' '-data' 'AAACk3ic3ZDNjgFBFIUPiRCx8CKIMH4SKyuzkMw8gTSmW0v7STUmVjzoLOZN2lfVGv0KKrlV55577k9dKTujS5IkKSz8Z1xB+WP9Yp75vuZeqfQMlrGKGvK11wlcA8/l6aCFVvh1/K12mukXNoSXqnB7Gdg13p9aKHfa6AcUa8A9RjvHj8BL3pjMgDoxfkCutSM1bY8QHKE5uOgJZOB8bOHmCKm9JWLISCukqKG2+nTraqieez9cbx+9YRrPdZ+i6miiT31hrfs/Z4/57QwdNIZsy7a5DTPYmTyd79ux24jcbt/5r8+MVzZVNrMd2HMDvgBmTw==' '-bridge_url' '172.17.220.8:33475' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/fpv_replay_p1.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/normalized/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/src/fpv_m13_top.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/fpv_m13_replay_top.sv
elaborate -top fpv_m13_replay_top
clock u_harness.clk_hipi
clock u_harness.clk_sys
reset -expression {!u_harness.rst_hipi_n} -expression {!u_harness.rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 60s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/replay_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/M13HIPI/fpv_proj_c31r5_p1_replay/replay_results.txt
exit -force
