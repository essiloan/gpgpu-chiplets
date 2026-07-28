# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 23:50:39 CST
# hostname  : Practical_Training.(none)
# pid       : 9675
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:35833' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZDLSsNQFEVXBVHEgT9StVWrA0eKA8EnCA5DH6amxKQktQ718xz2E/yTuJLYlnyCB869e+9z7nlcWNr5Z1EUNWz9LLUWTSv5RlN5/GrcsLkObunbtAmZMhfvigf0mTHkVb4nT0gJ+FCN1GFHbUqmOpEtODAz5Y0XUc6Z54W5A3ksHnnnvhxbJ5ePfVv6uzXLHpE4NmdWReeiTC3Uh9UckbUTI5kv6go1atPh1G7HnHBE1/uQntHQ/Mxp+lX3Zy6555YHbrjiiWvZnfrEGYLVFoGe2imxX/fvR8ofiMXf/3S/9T77q120X3KOWh8=' '-bridge_url' '172.17.220.8:36311' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/joint2.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_joint2/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_joint2_top.sv
elaborate -top wp_wc_joint2_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 500s
prove -all
