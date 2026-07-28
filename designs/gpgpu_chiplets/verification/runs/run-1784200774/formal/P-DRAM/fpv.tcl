# fpv.tcl — P-DRAM partition, RTL-C-0009, attempt 3 with memory abstraction
#
# Abstraction rationale:
#   dram_stack_blackbox.sv: store_q is SPARSE_DEPTH=256 entry behavioral storage array.
#   P_DRAM_INIT_PROGRESS / P_READY_STABLE concern only FSM state registers
#   (bb_state_q, refresh_overdue_count_q, ctrl_state_q, refresh_debt_count_q,
#   ue_count_global_q). Storage contents are irrelevant to these properties.
#   Memory abstraction: -bbox_a 64 blackboxes all arrays > 64 words at elaboration.
#   normalize.diff: `default_nettype none -> wire only (0 functional changes).

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top -bbox_a 64
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_time_limit 300s
prove -all
report -summary
report -results
exit
