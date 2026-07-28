# fpv.tcl -- WCOMPLETION partition, RTL-C-0018 RE-DERIVATION (run-1784602218).
# Bound to the SEALED RTL-C-0018 dram_stack_controller.sv (sha 532b93dd) and the
# AUTHORIZED M15 storage-data abstraction (re-mitered for soundness this round).
# Clock clk_mem; reset !rst_mem_n; induction steering {Hp N Tri} to beat the 4094
# INIT depth wall (write-path invariants are inductive and do NOT need to reach cycle 4094).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
prove -all
report -summary
report -results
exit
