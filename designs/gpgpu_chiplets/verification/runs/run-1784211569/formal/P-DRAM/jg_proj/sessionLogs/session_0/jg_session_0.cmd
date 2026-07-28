# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-16 22:32:27 CST
# hostname  : Practical_Training.(none)
# pid       : 3411526
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:37519' '-style' 'windows' '-exitonerror' '-data' 'AAACJ3ic1ZFZDsFgFIUPiRDxYCMIMSZeiFcJNiCmVptqpTU8sizLsZP6/jaGLsFNbv9zzp1T6W3DWxzHKcw931pOWTM8n1Xm98wrFb7BIl5STZaOuoAr4LVWOmmjPbwK9xVoqSuqgy6V0Y4KUV3YQw0yAx20A0Xq8x2Tu4Z74C1vRKVNnwhuU2v8TE8zwwF75JyS6AUUoln4JtnDobdPJKQi7ZCimprqMa2tFqipjroaELXID9lmlUyfkTfRQiNNYS6Tlz+7m8vNpd6f3ZH+rfpnd+wFX/FS4A==' '-bridge_url' '172.17.220.8:40201' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/jg_proj/.tmp/.postCmds.tcl'
# fpv.tcl — P-DRAM partition, RTL-C-0009, iteration 3 (run-1784211569)
#
# Normalization: default_nettype none -> wire (1-line each file; functionally identical).
# Provenance: normalize.diff in this dir; Verilator-clean elab verified.
# No abstraction: bbox PROHIBITED this iteration (coordinator §10.5 policy).
# Timeout: none at runner level; per-property budget = 7200s each (2h/property).
#
# Clock/Reset (from compiled contract, never guessed):
#   clock  : clk_mem
#   reset  : !rst_mem_n  (async active-low)
#
# Must-prove: P_DRAM_INIT_PROGRESS, P_READY_STABLE
# Cover (reachability/non-vacuity): COV_M14_REACHED_READY, COV_M15_REACHED_READY,
#   COV_M15_OVERDUE_NONZERO_IN_READY, COV_M14_REACHED_FAILED, COV_M14_TEMP_CRIT_ESCALATION

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_per_property_time_limit 7200s
prove -all
