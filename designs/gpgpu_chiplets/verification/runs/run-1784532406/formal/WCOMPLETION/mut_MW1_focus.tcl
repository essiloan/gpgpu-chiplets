analyze -sv09 -define MUTATION_MW1_NO_COUNTDOWN /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
assume -name no_reads {axi_arvalid == 1'b0}
set_engine_mode {Hp Tri B}
set_prove_per_property_time_limit 240s
prove -property { wp_wc_ff_top.g_wprop[0].P7_DECR }
prove -property { wp_wc_ff_top.g_wprop[1].P7_DECR }
prove -property { wp_wc_ff_top.g_wprop[2].P7_DECR }
report -summary
exit
