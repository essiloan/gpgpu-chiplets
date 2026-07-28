# fpv.tcl -- WCEQUIV partition, C0019 vs C0020 FIFO sequential equivalence (run-1784633805).
# Miter: two M14 instances (C0019 + C0020), same inputs, compared on W/B/R FIFO state +
# observable AXI responses + TSV command channel.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCEQUIV/normalized/dram_stack_controller_c0019.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCEQUIV/normalized/dram_stack_controller_c0020.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCEQUIV/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/formal/WCEQUIV/src/wp_wcequiv_fpv_top.sv
elaborate -top wp_wcequiv_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary
report -results
exit
