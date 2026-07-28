# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:25 CST
# hostname  : Practical_Training.(none)
# pid       : 601020
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40257' '-style' 'windows' '-exitonerror' '-data' 'AAACMXic1ZDNDsFQEIUPiRCx8CLUX4LEirUFG8vGX6mUSutnyVN5Ag/iTeq7WpU+gmmm98yZOTN3rvS1wS2KohjmXl8up6yZOJ9lJvfMKRV+ySJeUk2OjrqAK+CF5jppqS1xlfggX7ausC68VIY7KoDdET1lUelrrzUoVI//kNoFsQdecYYoN/QJiTdojZ/paWa4YI+a0yd7AQVwDr783MOl94FMgCLuEKOamuoyraO+GulnofSp2KM102caaawptVayo53e3cxvownUSl7BbO2BH3+2Uz29OfYGt6hUog==' '-bridge_url' '172.17.220.8:33323' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- WCMR1 partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + AUTHORIZED
# control-equivalent M15 storage-data abstraction. Per-property time limit 90s
# (was 60s — INCREASED per Phase C). Engine: Hp N Tri.
# Carries the CORRECTED G_BIND + P_ALLOC_SINGLE_ARM + P_SCHED_SINGLE_EMIT.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
