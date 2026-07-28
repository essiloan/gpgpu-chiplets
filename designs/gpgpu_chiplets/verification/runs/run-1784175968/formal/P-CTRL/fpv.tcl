# P-CTRL FPV Tcl — R-CTRL-INGRESS (M06 proxy: sva_system_csr from wp_ctrl_sva.sv)
# verif_candidate_id: VER-C-7B25057F1306  partition: P-CTRL
# Clock/Reset: clk (500MHz); rst_n async_assert_sync_release

analyze -sv09 {/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CTRL/src/wp_ctrl_sva.sv}
elaborate -top sva_system_csr
clock clk
reset -expression {!rst_n}
get_design_info
prove -all
report -summary
report -property -all
exit
