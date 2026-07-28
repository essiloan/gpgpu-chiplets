# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:46:45 CST
# hostname  : Practical_Training.(none)
# pid       : 4097582
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33931' '-style' 'windows' '-exitonerror' '-data' 'AAACS3ic1ZFLTsJQGIU/TIzGMHAj+AR14EjjwMQXiQnDBtBiSQXSAjrT9bkKd1K/thbSJfAnt/ec8797obLLryzLStj4rbQGdcv5Vl3pftdu2F47dzy7tAiZsRQ3xQP6zBnyJt+XT5gS8KEaqcOe2oxEdSz74dDIKe+8ilIu/F4ZO5DH4hfv1MyRdVL5yNz8LKyZ94jEsTHzwrsUJWqhZ1jMEVl7oicxo6xQohbHnNutTYdTTryPONMbGp84Tb/o3uOaR+554o4bnrmVPaiPnSFYbREYveDz/1/ku8cbu1n5ktVGB6tttD8DGFm2' '-bridge_url' '172.17.220.8:44907' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_aux/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_aux/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv_aux.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_aux/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_aux_top.sv
elaborate -top wp_wc_aux_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 500s
prove -property { wp_wc_aux_top.AUX_CREDIT }
