# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:46:31 CST
# hostname  : Practical_Training.(none)
# pid       : 4127250
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34531' '-style' 'windows' '-exitonerror' '-data' 'AAACLXic1ZDJDsFgFIUPiRCx8CI1hBgSK9YWbCybGkqlaFrDkqey9ijepL6/NaSP4Ca3/znnzpU+NrjGcZzC3POj5ZQ1w/NZZXLLvFLhFyziJVlyFegMroDncnTUQht4Fb7XQbYuqB66VEYLFKJuYQ/VyTxopxUoUo/vkNw53AcveSMq1/SJ4GtqjZ/oaWZ4YJ+cYxI9g0I0F18ke3j03hMJqUg7pMhSU12mtdVXI0E9dYi65Ids4yTTZxpprCm59feN9nd3M79FJP0D5mIffP+ze2rfzbEXichUNQ==' '-bridge_url' '172.17.220.8:33253' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/fpv_proj_c31/.tmp/.postCmds.tcl'
# fpv.tcl -- WCMR1 partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + AUTHORIZED
# control-equivalent M15 storage-data abstraction. Per-property time limit 90s
# (was 60s — INCREASED per Phase C). Engine: Hp N Tri.
# Carries the CORRECTED G_BIND + P_ALLOC_SINGLE_ARM + P_SCHED_SINGLE_EMIT.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
