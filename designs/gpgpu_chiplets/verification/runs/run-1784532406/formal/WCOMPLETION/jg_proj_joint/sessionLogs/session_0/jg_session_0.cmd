# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 23:31:33 CST
# hostname  : Practical_Training.(none)
# pid       : 4175087
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:32769' '-style' 'windows' '-exitonerror' '-data' 'AAACS3ic1ZBLSsNgFIW/CqKIAzdS36+BI8WB4KsgOAxtNTUlJiWpdairc+ga3En8/oRUsgR/uLnnnPsOtO/so6qqBvZ+Wq1H9wW+0lUGnx0Pq3/BNW2dPjEzFuJN8Yghc8a8yLfkGTkR76qJOmyozShUp7JvdszMeeVZVHLq99zckTwVP+lLKyf2KeUTa4O92TPMSMSpOfM6uhAVarE2rvdI7J0ZKaxoOjSozx4nTjvkiAP29bscG43NL9xmWE9/5II7brjnmkseuJLdqk/dIVpeEWm5k7L6vvA/wv2p+OufXtdes728xPcLJPVZtw==' '-bridge_url' '172.17.220.8:39037' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/joint.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_joint_top.sv
elaborate -top wp_wc_joint_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 600s
prove -all
