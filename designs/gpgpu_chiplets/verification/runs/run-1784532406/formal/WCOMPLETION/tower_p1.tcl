analyze -sv09 +define+ASSUME_L1 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 +define+ASSUME_L1 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 +define+ASSUME_L1 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_tower_top.sv
elaborate -top wp_wc_tower_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 200s
prove -property { wp_wc_tower_top.WRPEND_POP }
prove -property { wp_wc_tower_top.NOALIAS }
prove -property { wp_wc_tower_top.INJ }
report -summary
exit
