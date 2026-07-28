# fpv_miter.tcl — control-projection equivalence miter for RTL-C-0012.
# run-1784311272. Re-confirms M15 abstract/concrete equivalence under RTL-C-0012 context.
# M15 and the abstraction are UNCHANGED from RTL-C-0009; this run is the mandatory
# re-proof that the abstraction is sound for the RTL-C-0012 candidate.
#
# Engine: Hp N Tri (induction-steered — same as RTL-C-0009 miter proof).
# The equivalences are k-inductive: identical control next-state logic + identical inputs
# => pairwise register equality is preserved step-to-step. Does NOT require reaching
# the 4094-cycle INIT depth.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter/dram_control_projection_miter.sv
elaborate -top dram_control_projection_miter
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
