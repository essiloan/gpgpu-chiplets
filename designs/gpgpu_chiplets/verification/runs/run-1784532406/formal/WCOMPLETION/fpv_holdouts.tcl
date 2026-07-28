# fpv_holdouts.tcl -- focused induction-only prove of the 4 starved holdouts:
#   P4_CREDIT_CONSERVATION, P7_SAT[*], A_NO_MW2_COLLISION, A_NO_MW4_DUEFULL.
# No covers in scope -> deep BMC cannot starve these inductive assertions.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 600s
prove -property { wp_wcompletion_fpv_top.P4_CREDIT_CONSERVATION }
prove -property { wp_wcompletion_fpv_top.A_NO_MW2_COLLISION }
prove -property { wp_wcompletion_fpv_top.A_NO_MW4_DUEFULL }
prove -property { wp_wcompletion_fpv_top.g_wprop[0].P7_SAT }
prove -property { wp_wcompletion_fpv_top.g_wprop[1].P7_SAT }
report -summary
report -results
exit
