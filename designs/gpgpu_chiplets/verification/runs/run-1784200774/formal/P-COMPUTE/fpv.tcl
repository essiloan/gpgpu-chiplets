# P-COMPUTE FPV Tcl -- RTL-C-0009 re-verification
# verif_candidate: run-1784200774  partition: P-COMPUTE
# Clocks: clk_sys (AXI4-Lite CSR domain) + clk_gpgpu (GPU launch FSM)
# Reset: TWO -expression flags on ONE reset command (required to cover both domains).
#        Separate reset -expression commands trigger WRS005 and only the last applies.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/wp_compute_fpv_top.sv
elaborate -top wp_compute_fpv_top
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
prove -all
report -summary
report -results
exit
