analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 400s
prove -property { wp_wc_ff_top.COV_M14_READY }
prove -property { wp_wc_ff_top.COV_WRITE_DISPATCH }
prove -property { wp_wc_ff_top.COV_WRITE_DUE }
prove -property { wp_wc_ff_top.COV_B_ENQUEUE }
prove -property { wp_wc_ff_top.COVER_MW2_COLLISION }
prove -property { wp_wc_ff_top.COVER_MW4_DUEFULL }
prove -property { wp_wc_ff_top.A_NO_MW2_COLLISION }
prove -property { wp_wc_ff_top.A_NO_MW4_DUEFULL }
report -summary
exit
