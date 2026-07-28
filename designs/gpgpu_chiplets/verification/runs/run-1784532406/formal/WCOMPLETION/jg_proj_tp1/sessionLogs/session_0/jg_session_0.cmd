# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 23:16:56 CST
# hostname  : Practical_Training.(none)
# pid       : 4151319
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:46083' '-style' 'windows' '-exitonerror' '-data' 'AAACTXic1ZBLSsNgFIW/CqJIB26kvl8DR4oDwScIDkNbTU2JbUhiO9T1iYtwJ/HLH1rJEvrDzT3n3Hdg8c4/q6pqYOd3oXVov5qvtZXHr5aH9f/ghrZJj5iMmbgrHtCnZMibfFs+YUrEXDVRhy21jFx1LPtm18wp77yKCs78Xpg7kKfiF31h5cg+hXxkbW0f9qxnJOLUnDJEZ6JcLdaGYY/E3hMjuRVNhwb12OfUaUccc8iBfo8To7H5udv0w/RnLrnnlgduuOKJa9md+tgdouUVkXMy+zX/or49Ff+s5GWlWfMwKwo37Szv8f0BhzdZtw==' '-bridge_url' '172.17.220.8:35461' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_tp1/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_tp1/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/tower_p1.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_tp1/.tmp/.postCmds.tcl'
analyze -sv09 +define+ASSUME_L1 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 +define+ASSUME_L1 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 +define+ASSUME_L1 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_tower_top.sv
elaborate -top wp_wc_tower_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 200s
prove -property { wp_wc_tower_top.WRPEND_POP }
