# fpv.tcl -- WCOMPLETION partition, RTL-C-0018 write self-completion adjudication.
# M14 = current working-tree dram_stack_controller.sv (sha fc077159..., under test)
# M15 = miter-validated control-equivalent storage abstraction (run-1784211569,
#       AUTHORIZED reused; over-approximates M15 read data -> a fortiori sound for
#       M14-internal write-path safety properties, which consume no M15 read data).
# Clock clk_mem; reset !rst_mem_n. Induction steering to beat the 4094 INIT depth wall
# (write-path invariants are inductive; do NOT need to reach cycle 4094).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 12s
prove -all
report -summary
report -results
exit
