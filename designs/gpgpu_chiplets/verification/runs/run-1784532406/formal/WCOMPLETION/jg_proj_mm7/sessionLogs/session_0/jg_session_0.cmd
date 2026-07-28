# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:27:23 CST
# hostname  : Practical_Training.(none)
# pid       : 4063880
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33631' '-style' 'windows' '-exitonerror' '-data' 'AAACS3ic1ZDLTsJQFEUXJkZjGPgj+ELEgSONAxOfiQnDBpBCSQukrTjU7/Mr/JO62gZMP8GTnHv33ufc87iwsavPoihq2PrZaC2aVvKdpvLy1bhh9y+4p+/TIWTFWtwWjxiSM2YmP5QvWBLwoRqpw4HailR1Lvvm2MwlCRNRxqXntbkjeSx+8858ObVOJp/6tvR3a5Y9InFsTl5F16JULdTH1RyRtRdGUl/UFWrU4ZS+3c7p0eXM+4QLo6H5qdMMq+4DbnjigWfuueWVO9mj+twZgu0WgfmJ1eq/KHeP/+1miTVyz8BYn6PtNtovySFZJg==' '-bridge_url' '172.17.220.8:45355' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mm7/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mm7/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_M7.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mm7/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_M7_EARLY_CREDIT_RETURN /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.P4_CREDIT_CONSERVATION }
