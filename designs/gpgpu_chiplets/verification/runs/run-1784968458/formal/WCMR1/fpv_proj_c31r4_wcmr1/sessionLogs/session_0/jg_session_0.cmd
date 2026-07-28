# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 16:53:37 CST
# hostname  : Practical_Training.(none)
# pid       : 191259
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38633' '-style' 'windows' '-exitonerror' '-data' 'AAACPXic1ZHNTsJQEIUPJkZjWPgitTHKjwkrXLPAjUtCC4WSSptbLEt4Kp7DR/BN6nfvpZA+gpNM55yZMz83lRobHeq69rDz2+Q6apvlN+3M9NiK0u21eIffK1CiQhW4C440106x1vBH+Fa5ZtqTTcl7va1n4JNCdLm+tASVGvIdo4zgGXhBLOlbMaWEr9hj/ZuJdkMKztDsXLUCGXIJHrsrUmZvqRg6/ASPAj1rwLZXvanvYs/tTtAbrpm77Z9610QfaMPzC58ulz8wo0CbawP7+WfvmF1ut/tfqBh67V+K6TJwZ3/Vvlc4' '-bridge_url' '172.17.220.8:41043' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/fpv_proj_c31r4_wcmr1/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/fpv_proj_c31r4_wcmr1/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/fpv_proj_c31r4_wcmr1/.tmp/.postCmds.tcl'
# fpv.tcl -- WCMR1 partition on RTL-C-0031 canonical bytes (run-1784968458).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + AUTHORIZED
# control-equivalent M15 storage-data abstraction. Per-property time limit 90s
# (was 60s — INCREASED per Phase C). Engine: Hp N Tri.
# Carries the CORRECTED G_BIND + P_ALLOC_SINGLE_ARM + P_SCHED_SINGLE_EMIT.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
prove -all
