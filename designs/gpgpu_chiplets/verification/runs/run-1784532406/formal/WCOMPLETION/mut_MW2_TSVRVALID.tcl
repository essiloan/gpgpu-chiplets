analyze -sv09 -define MUTATION_MW2_TSVRVALID_COMPLETES_WRITE /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 500s
prove -property { wp_wc_ff_top.g_wprop[0].P2_TSVRVALID_NO_WRITE_CLEAR }
report -summary
exit
