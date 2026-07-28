analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 150s
prove -property { wp_wcompletion_fpv_top.g_wprop[0].P7_SAT }
prove -property { wp_wcompletion_fpv_top.g_wprop[7].P7_SAT }
prove -property { wp_wcompletion_fpv_top.A_NO_MW2_COLLISION }
prove -property { wp_wcompletion_fpv_top.A_NO_MW4_DUEFULL }
report -summary
exit
