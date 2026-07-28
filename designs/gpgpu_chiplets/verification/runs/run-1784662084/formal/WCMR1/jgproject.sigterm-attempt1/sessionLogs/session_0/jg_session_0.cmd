# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-22 04:28:15 CST
# hostname  : Practical_Training.(none)
# pid       : 428708
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:42171' '-style' 'windows' '-exitonerror' '-data' 'AAACJ3ic1ZFLDsFQGIVPJULEwEaqiGBgxNiAiaF4VqVU2mLIqgysxk7qu61HugR/c3vPOf87V/pY/5okSQat50ezlDfDC3llfMvdUvHnLHHKsrXRUWdwFbzQXLGW2sJr8IMCzXRB9dClCtpRIeoO9pBDZKC91qBIPf4DYhdwH7zijsh0qRPBXXLNOVHT9PDAPjFx6j2DQrQNZ5nO4VH7gCckI6uQIVtNdenWVoevpUaKHTIDIvbkmu5TDTXShFiHad3v3Guqx+/dza4++P43m2SvVf9Ojr0Aq7JTUw==' '-bridge_url' '172.17.220.8:39185' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/jgproject/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/jgproject/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/jgproject/.tmp/.postCmds.tcl'
# fpv.tcl -- WCMR1 partition: RTL-C-0021 dram_stack_controller compiled with MUTATION_MR1_TAG_INDEX.
# Purpose: adjudicate MR1 (single mutation): does compiling dispatch_lat_idx = tag_q[...]
# (aliased to incoming tag, allows live-index reuse) produce a legal distinguishing CEX
# on P_ALLOC_NO_LIVE_REUSE? If yes -> legal distinguishing CEX (mutation caught). If
# PROVEN -> EQUIVALENT (mutation cannot cause semantic miss). If undetermined -> OPEN.
analyze -sv09 -define MUTATION_MR1_TAG_INDEX /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -property {wp_wcmr1_fpv_top.P_ALLOC_NO_LIVE_REUSE}
