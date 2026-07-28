# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-16 21:02:25 CST
# hostname  : Practical_Training.(none)
# pid       : 3181681
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:44055' '-style' 'windows' '-exitonerror' '-data' 'AAACJ3ic1ZFZCoJQGIVPQRTRQxtpJLCHXopeg2oDYoNmWIo2PNayWk47se8qDS6h/3K955x/Rulto1uapjksPd9aSUUzvFxUFvfCK1W+ziq3ppZcRbqAG+CVHJ201g7ehB8VytYV1UeX6miRYtQ97KEOkaEO2oISDflOiF3BA/CGNyHTo04C98g190xN08MHB8ScMu8FFKO53HU2h0/tI56YjLxCjlrqyaLbQH11ORZngNclPmYaJ+s+J26qpcaawfZ0tn9mN5ubTYM/2yP/W+3P7NgLWzFS2A==' '-bridge_url' '172.17.220.8:35359' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/jg_proj/.tmp/.postCmds.tcl'
# fpv.tcl — P-DRAM partition, RTL-C-0009, attempt 3 with memory abstraction
#
# Abstraction rationale:
#   dram_stack_blackbox.sv: store_q is SPARSE_DEPTH=256 entry behavioral storage array.
#   P_DRAM_INIT_PROGRESS / P_READY_STABLE concern only FSM state registers
#   (bb_state_q, refresh_overdue_count_q, ctrl_state_q, refresh_debt_count_q,
#   ue_count_global_q). Storage contents are irrelevant to these properties.
#   Memory abstraction: -bbox_a 64 blackboxes all arrays > 64 words at elaboration.
#   normalize.diff: `default_nettype none -> wire only (0 functional changes).

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/wp_dram_fpv_top.sv
elaborate -top wp_dram_fpv_top -bbox_a 64
