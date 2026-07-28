# P-COMPUTE FPV Tcl — R-CMD-ATOMIC / R-EXACTLY-ONCE / R-SRC-ID-REMAP
# verif_candidate_id: VER-C-7B25057F1306  partition: P-COMPUTE
# Clock/Reset: clk_sys+clk_gpgpu (500MHz); rst_sys_n / rst_gpgpu_n async_assert_sync_release

analyze -sv09 {/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/src/wp_compute_sva.sv}
elaborate -top wp_compute_sva
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n}
reset -expression {!rst_gpgpu_n}
get_design_info
prove -all
report -summary
exit
