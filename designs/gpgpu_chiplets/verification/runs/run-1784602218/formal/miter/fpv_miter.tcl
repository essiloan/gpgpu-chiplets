# fpv_miter.tcl -- control-projection miter RE-RUN on RTL-C-0018 M15 (run-1784602218).
# Concrete M15 = RTL-C-0018 sealed dram_stack_blackbox.sv (sha 6b0e1d2d, byte-identical to
# RTL-C-0009; M15 has had NO delta since RTL-C-0009). Abstract M15 = AUTHORIZED storage-data
# abstraction. Reduced SPARSE_DEPTH=4 for both instances; LAT_PIPE_DEPTH full.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/src/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/src/dram_control_projection_miter.sv
elaborate -top dram_control_projection_miter
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
prove -all
report -summary
report -results
exit
