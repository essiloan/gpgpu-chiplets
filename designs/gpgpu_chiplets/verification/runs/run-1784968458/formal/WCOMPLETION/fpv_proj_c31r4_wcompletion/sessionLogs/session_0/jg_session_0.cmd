# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:53:48 CST
# hostname  : Practical_Training.(none)
# pid       : 192673
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40565' '-style' 'windows' '-exitonerror' '-data' 'AAACYXic1ZHNasJQEIWPgrRIF76ISqnWCq4qXQhqFQSXorHRSGok8WfZPptP0mXfIn73XqLkEbwwmXPm58wMkbLX+UnT1MHCXxYrKP8ML+Yj49+cl0q35AP2qKp87XQEP4EXmmsvT2t4Bb5VpJlORAPirt7kQ/BZdeoifesLlOiN7zuVC3gIXuIT+laoJPAVc4wdUDQTAnBIzd5mj6CYmI95dosA7S2ZmA6n4FBVz2oxraG2Xq1v2tk+9THbzO30qbr61EAj9fWhiXqwoa0y19auV5TR29EXaQP7v+ObZtc7zC4vKMbomL/n2YuyzdwO9l0Anuxd8Q==' '-bridge_url' '172.17.220.8:40447' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/fpv_proj_c31r4_wcompletion/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/fpv_proj_c31r4_wcompletion/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/fpv_proj_c31r4_wcompletion/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + AUTHORIZED M15
# abstraction. Carries P1-P7/L1 + CORRECTED G_BIND/P_ALLOC_SINGLE_ARM/P_SCHED_SINGLE_EMIT.
# Per-property time limit 120s; prove -all.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
