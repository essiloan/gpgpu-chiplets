# P-COMPUTE FPV Tcl -- RTL-C-0009 RE-RUN this round (run-1784211569), not reused.
# Clocks: clk_sys + clk_gpgpu. Reset: two -expression on one reset command.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-COMPUTE/wp_compute_fpv_top.sv
elaborate -top wp_compute_fpv_top
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
