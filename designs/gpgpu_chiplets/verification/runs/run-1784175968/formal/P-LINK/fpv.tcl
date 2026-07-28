# P-LINK FPV Tcl — R-HIPI-REPLAY (SYS-053) / M11 hipi_endpoint PARTIAL
# verif_candidate_id: VER-C-7B25057F1306  partition: P-LINK
# Clock/Reset: clk_hipi (500MHz); rst_hipi_n async_assert_sync_release

analyze -sva {/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-LINK/src/wp_link_sva.sv}
elaborate -top wp_link_m11_sva_bind
clock clk_hipi
reset -expression {!rst_hipi_n}
get_design_info
prove -all
report -summary
report -property -all
exit
