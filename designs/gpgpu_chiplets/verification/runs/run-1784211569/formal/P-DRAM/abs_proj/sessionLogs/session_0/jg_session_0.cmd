# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-17 09:40:42 CST
# hostname  : Practical_Training.(none)
# pid       : 522756
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41379' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZFLDsFgFIUPiRAxsBGEeCYmxFSCDUg9SqUeaYsh67ISQzup72/RdAlucvufc+47lb7Wv4VhGMPM66tllDbDs2llek+9Ui4J5vGCKrJ10gVcAi9kKdBSW3gZftBRc11RHXSpiHaSh7qDPVQj86i91iBfXb5DchdwF7zi9anc0MeHb6g1fqanmeGAXXKCKHoBeWg2voz2cOh9IOJREXeIUUV1dZjWVANUV0tt9Yja5HtsY0XTJ+SNNNNAY5jZymdusr253dzqgp9/d0lA3KJ70jv+j/NPvPq7DXsDKxhZxQ==' '-bridge_url' '172.17.220.8:42119' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abs_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abs_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/fpv_abs.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abs_proj/.tmp/.postCmds.tcl'
# fpv_abs.tcl — P-DRAM must-prove on the control-equivalent storage-data abstraction.
# RTL-C-0009, run-1784211569 abstraction round.
#   M14 = sealed normalized dram_stack_controller.sv (byte-identical)
#   M15 = verification-owned dram_stack_blackbox_abs.sv (storage data content cut)
# Clock clk_mem; reset !rst_mem_n.
#
# Both must-prove properties are inductive safety properties:
#   P_DRAM_INIT_PROGRESS — invariant relating bb_state_q and refresh_overdue_count_q (the
#     fix-A gating establishes overdue==0 while in INIT/RESET; inductive on the FSM).
#   P_READY_STABLE — 1-step safety on the M14 FSM guard.
# Neither needs to reach cycle 4094, so steer to induction engines (Hp/N/Tri) instead of
# letting bounded BMC spin on the deep INIT reachability. No RTL / no property change.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/wp_dram_fpv_abs_top.sv
elaborate -top wp_dram_fpv_abs_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 1800s
prove -all
