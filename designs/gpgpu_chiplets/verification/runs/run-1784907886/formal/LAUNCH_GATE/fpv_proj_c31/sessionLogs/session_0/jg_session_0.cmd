# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:46:18 CST
# hostname  : Practical_Training.(none)
# pid       : 4126232
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:37233' '-style' 'windows' '-exitonerror' '-data' 'AAACRXic1ZDLSsNQFEVXhaJIB/2R+qCiFZyoiA5EENpx6cPUSGxLUutQv82xH+GfxHVvaCWf4IGTu/c+78DGLj7Ksqxg42ejNahb4Dt15fGz9kLzL7ir79EhYcla3BKPGbFiwrO8LZ+zYMi7aqoO+2pLctUX2TeHZi545UlU0PN7Ze5YnomnvoWVM/sU8pm1wd/sGWak4sycVYyuRblaok/iHqm950ZyK6oOFepwzJnTTjjnKKIep0YT83O3GcXp91wy4IFr7px3K+tzE7PCvcPtHWGXrh2rvxGuz8Rf//i2g+0V2i+Lnlfv' '-bridge_url' '172.17.220.8:35251' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 gpgpu_subsystem_wrapper.sv (M08 launch doorbell).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
