# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-16 22:27:12 CST
# hostname  : Practical_Training.(none)
# pid       : 3396221
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:46435' '-style' 'windows' '-exitonerror' '-data' 'AAACXXic1ZFZDsFQGIUPiRDxYCMIMSZeiFcJNtCYSqWGtMUj67MGD3ZS321jaKzATf7ec84/90qv072EYRjD1OOlpZQ8hqeTyviauKXMx5nFcirJ1kEncAE801SB5lrDi/Cd9rJ0RnXQpTzaQR7qBnZThci9tlqCfLX59omdwV3wgtsnc0UdH74i19iRmqaHA3aJCSLvCeSh2dg8msOh9g6PR0ZcIUYlVdWiW101UFUNNdXBaxPvMc006j4ibqCJehrCtmQGiaobZrG+tjH/wuzugu9/vVn8otaPp/zej/ME93ZeJg==' '-bridge_url' '172.17.220.8:41997' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/fpv_mutation.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/jg_proj/.tmp/.postCmds.tcl'
# fpv_mutation.tcl — MUTATION TEST for P-DRAM partition (RTL-C-0009, run-1784211569)
#
# MUTATION: dram_stack_blackbox_mutant.sv has BS_READY/BS_DEGRADED guard removed
# so refresh_overdue_count_q increments unconditionally (also during BS_INIT/BS_RESET).
# Expected: P_DRAM_INIT_PROGRESS FALSIFIED (CEX produced).
# This proves the property has teeth — if the guard is missing, the property fires.
#
# Short timeout per property: 600s (mutation test needs CEX only, not full proof)

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation/dram_stack_blackbox_mutant.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
