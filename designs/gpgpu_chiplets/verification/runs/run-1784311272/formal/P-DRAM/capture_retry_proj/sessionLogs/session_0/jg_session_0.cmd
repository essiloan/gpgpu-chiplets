# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-18 03:57:05 CST
# hostname  : Practical_Training.(none)
# pid       : 3042053
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41131' '-style' 'windows' '-exitonerror' '-data' 'AAACWXic1ZHLDsFQFEU3iRAx8COIR8LAhJhK8APi1aoUza1HjPhCIx/gT2rdNkgn5k5yevfe53VPr/S27jWKogRmnm8to7RZnk0r41vqlHLfYB4vqCJHgU7gEniumQ5aaA0vw3faa6ozqocuFdECGdQN7K4amXtttQKF6vDtkzuH++AlZ0ilS58Q7lJr/UhPO8MD++Qc4ugJZNAcfBHfw6P3joihIumQoIrqajOtpSaorgasQdQh33CbWTx9RN5AE/U0hNmOAT2PZKyYb+K5RhfwdyP7P+z+PvjxR9slbzj9sWX1sxf2As2NXaI=' '-bridge_url' '172.17.220.8:43859' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/capture_retry_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/capture_retry_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/fpv_capture_retry.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/capture_retry_proj/.tmp/.postCmds.tcl'
# fpv_capture_retry.tcl — focused single-property retry for assert_m14_metadata_capture_D001
# Partition: P-DRAM / RTL-C-0012 / run-1784311272
# flow_id: VERIF-gpgpu_chiplets-1784311272
#
# Context: main FPV run (run-1784311272/jg_proj) proved 80/81 assertions.
# The single undetermined property is assert_m14_metadata_capture_D001.
# The N engine stopped at 3.87s (too shallow). Hp was killed by SIGTERM at depth 3
# after ~2286s. This focused run isolates the single property to give Hp full budget.
#
# Clock/Reset (from compiled contract, never guessed):
#   clock : clk_mem
#   reset : !rst_mem_n  (async active-low)
#
# Engine: Hp N Tri  — same as main run; Hp k-induction expected to close this.
# Per-property timeout: 7200s

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 7200s
prove -property {wp_dram_fpv_top.assert_m14_metadata_capture_D001}
