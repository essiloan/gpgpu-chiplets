# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 04:34:46 CST
# hostname  : Practical_Training.(none)
# pid       : 2484225
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:35585' '-style' 'windows' '-exitonerror' '-data' 'AAACLXic1Y9LDsFgFIUPiRAxsJFqPBIkRkYMJKxAvEqlaFpqyLrEYuykvr/16hLc5vY/59y39LbeJY7jFOYeby2nrBmezyqTa+aVCt9gES/JkiNfEbgCnmumoxbawKvwvQ6a6ozqoktlNF8B6hZ2l03mQTutQKE6/PvkzuEeeMkbUrmmTwhfU2v8RE8zwwV75ByTaAQK0Bx8kezh0ntPJKAi7ZAiS3W1mdbCm3xtddUg6pAfsM0smT4iq6mBhhrj9uvO6c/+5npzrQe+/eEttc/22BNqZFPl' '-bridge_url' '172.17.220.8:34387' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/fpv_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/fpv_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/fpv_proj/.tmp/.postCmds.tcl'
# fpv.tcl -- M13HIPI partition on RTL-C-0030 canonical bytes (run-1784833792, formal lane).
# Bound to RTL-C-0030 hipi_ctrl_cdc_bridge.sv (sha dc4284d2). Two clocks (clk_hipi + clk_sys),
# two resets. Per-property time limit 120s.
# Must-proves: P2_no_admit_during_inflight, P_gate_admission_req_mailbox_ready.
# P1_one_req_per_roundtrip: prior C21 had a depth-8 cex documented (not must_prove).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/src/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/logs/fpv_results.txt
exit -force
