# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-18 02:35:20 CST
# hostname  : Practical_Training.(none)
# pid       : 2904496
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40935' '-style' 'windows' '-exitonerror' '-data' 'AAACJ3ic1ZFLDsFgFIVPJULEwEZKPBIGJsRUgg2IV6kUTVs1ZFmWYyf1/W2KLsFNbv9zzn2nUm7De5IkGbReuWapaIaXisr8UXil8jdYwauy5chXDK6D11op0kYHeAN+1kVL3VBddKmG5itAPcKeapF50Uk7UKgB3zG5a7gH3vKGVO7pE8L31Bq/0tPMcMEeOVEajUEBmoNv0j1cep+JBFRkHTJkq60+03rqgtrqwDpEHfIDtlml02fkTbTQSFPYkcnLn93N5eZS78/uyP5W87M79gZWgVLQ' '-bridge_url' '172.17.220.8:46751' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/jg_proj/.tmp/.postCmds.tcl'
# fpv.tcl — P-DRAM partition, RTL-C-0012, run-1784311272
# VERIF-gpgpu_chiplets-1784311272 / candidate RTL-C-0012 / digest d-c653360bc1ee1e671e180ebb
#
# Normalization: default_nettype none -> wire (1 line; functionally identical).
# Provenance: normalize.diff in this dir; 1-line change verified by diff.
# Abstraction: dram_stack_blackbox_abs (storage-data cutpoint) — same scope as RTL-C-0009.
#   Miter re-run for RTL-C-0012 confirms control-equivalent projection still holds.
#
# Clock/Reset (from compiled contract, never guessed):
#   clock  : clk_mem
#   reset  : !rst_mem_n  (async active-low)
#
# Must-prove properties (9 total):
#   Inherited from RTL-C-0009: P_DRAM_INIT_PROGRESS, P_READY_STABLE
#   New D001 batch (RTL-C-0012 txn metadata):
#     assert_m14_metadata_capture_D001, assert_m14_metadata_stable_D001 (24 slots),
#     assert_m14_metadata_retire_D001 (24 slots), assert_m14_no_overwrite_full_D001 (24 slots),
#     assert_m14_8w_bound, assert_m14_same_cycle_hold, assert_m14_bid_matches_awid
#
# Per-property timeout: 7200s
# Engine mode: Hp N Tri  (induction-steered, same as RTL-C-0009 proved set)

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 7200s
prove -all
