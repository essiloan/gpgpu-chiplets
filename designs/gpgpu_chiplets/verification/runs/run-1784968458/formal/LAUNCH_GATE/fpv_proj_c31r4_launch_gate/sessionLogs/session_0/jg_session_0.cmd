# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:53:45 CST
# hostname  : Practical_Training.(none)
# pid       : 192008
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39083' '-style' 'windows' '-exitonerror' '-data' 'AAACYXic1ZLNasJAFIWPBVFKF76IluI/uFEpdlGEgq5DtEYj0UiidlmfrU/i0rdIv5lBJY/gwGTOuT/n3AuRrqf3m2WZg4XzNVZQ/hj+lI98nXKvVLwnS9yyqgq00xH8Ap7J115zreAV+FaxPP0QDYm7epOPwH96pS7WRgtQqg7fAZUzeAT+5k3pW6KSwpf4mHtA0TiE4Iiavc0eQQmxgDu3U4Rob8kkdDgFh6p6Uxu3hrpq2bdpvQPqE6bxrfun+ppqrKE+8BvBJnq3VWbb2m2LZ/R29MVawy4PvJN328PMUkcxQcej07ceZj6Pac0cC/cL/AN9AF2P' '-bridge_url' '172.17.220.8:45657' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/fpv_proj_c31r4_launch_gate/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/fpv_proj_c31r4_launch_gate/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/fpv_proj_c31r4_launch_gate/.tmp/.postCmds.tcl'
# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0031 canonical bytes (run-1784968458 / C31-R4).
# Bound to RTL-C-0031 gpgpu_subsystem_wrapper.sv (M08 launch doorbell). Canonical sha 57b495c7
# (normalized sha e796390a after nettype-normalization). The src/wp_launch_gate_fpv_top.sv has
# the $past-sampling repair (lines 142-153) which addresses the prior C30 b=3 CEX root cause
# (db_fire_sys is NBA-registered, gating must be sampled at $past 1).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
