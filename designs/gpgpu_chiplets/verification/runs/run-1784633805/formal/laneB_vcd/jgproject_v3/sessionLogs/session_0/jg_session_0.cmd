# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 22:39:00 CST
# hostname  : Practical_Training.(none)
# pid       : 2774069
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:42939' '-style' 'windows' '-exitonerror' '-data' 'AAACR3ic1ZFJDoJAFEQLE6MxLryIU3BauPIGnsDggGIQDSAu9Xgew5vgo1s0HMFPml9Vf2yQSpvf8zy30HmVmqOqFbxWVZaPipfqv2CD01RXvi7KwG3wWp5SbXSAd+CRzlrphhqgSy20i2LUI+ypPplnnbQDJZrxXpC7hofgLT6hck+fBL6ntjhXehYzAnBITmqiGShG8zkbs0dA74hITIXtYFFXQ02ZNtJELs9MA42J+uTHbOOZ6SE+oueCaRkdt2hHM9/uv0NLTcz9fIni5uFf3sv+w5K76n3vgr0Bgg1acA==' '-bridge_url' '172.17.220.8:44269' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_v3/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_v3/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/fpv_vcd3.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/jgproject_v3/.tmp/.postCmds.tcl'
# Lane-B VCD deck v3 — Tri-only, per-property, with REAL VCD dump via prove -dump_trace.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Tri}
set_per_property_time_limit 90s
prove -property {wp_wcompletion_fpv_top.g_gbind[0].genblk1.GBIND_LEMMA_0} \
  -dump_trace -dump_trace_type vcd \
  -dump_trace_dir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/gbind
prove -property {wp_wcompletion_fpv_top.P_ALLOC_SINGLE_ARM} \
  -dump_trace -dump_trace_type vcd \
  -dump_trace_dir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/laneB_vcd/vcd/single_arm
report -results
exit
