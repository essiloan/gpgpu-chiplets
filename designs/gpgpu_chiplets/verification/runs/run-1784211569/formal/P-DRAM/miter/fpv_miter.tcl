# fpv_miter.tcl — control-projection equivalence miter (concrete-precise vs abstract M15).
# RTL-C-0009, run-1784211569 abstraction round. Reduced precise instance SPARSE_DEPTH=4.
#
# The equivalence properties are k-inductive: both instances have byte-identical control
# next-state logic fed identical inputs, so pairwise register equality is preserved step to
# step and holds at reset. They do NOT require reaching the 4094-cycle INIT depth. We steer
# the proof to the induction engines (Hp/N) rather than letting bounded BMC (B/AM) spin on
# the deep INIT reachability. This is a proof-orchestration choice; it changes NO RTL and NO
# property semantics.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/miter/dram_control_projection_miter.sv
elaborate -top dram_control_projection_miter
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info

# Steer to induction: Hp (help/induction) + N (interpolation) prove k-inductive equivalences
# without deep BMC. Keep a bounded per-property limit.
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
