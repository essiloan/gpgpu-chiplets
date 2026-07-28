# fpv_abs.tcl — P-DRAM must-prove on the control-equivalent storage-data abstraction.
# RTL-C-0009, run-1784211569 abstraction round.
#   M14 = sealed normalized dram_stack_controller.sv (byte-identical)
#   M15 = verification-owned dram_stack_blackbox_abs.sv (storage data content cut)
# Clock clk_mem; reset !rst_mem_n.
#
# Both must-prove properties are inductive safety properties:
#   P_DRAM_INIT_PROGRESS — invariant relating bb_state_q and refresh_overdue_count_q (the
#     fix-A gating establishes overdue==0 while in INIT/RESET; inductive on the FSM).
#   P_READY_STABLE — 1-step safety on the M14 FSM guard.
# Neither needs to reach cycle 4094, so steer to induction engines (Hp/N/Tri) instead of
# letting bounded BMC spin on the deep INIT reachability. No RTL / no property change.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/wp_dram_fpv_abs_top.sv
elaborate -top wp_dram_fpv_abs_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
