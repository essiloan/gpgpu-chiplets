analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_aux_top.sv
elaborate -top wp_wc_aux_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 500s
prove -property { wp_wc_aux_top.AUX_CREDIT }
prove -property { wp_wc_aux_top.P4_CREDIT_CONSERVATION }
prove -property { wp_wc_aux_top.A_NO_MW4_DUEFULL }
report -summary
exit
