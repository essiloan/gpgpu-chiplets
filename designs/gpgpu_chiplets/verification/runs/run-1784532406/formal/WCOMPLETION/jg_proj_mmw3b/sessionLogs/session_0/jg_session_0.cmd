# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:19:23 CST
# hostname  : Practical_Training.(none)
# pid       : 4049669
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:37837' '-style' 'windows' '-exitonerror' '-data' 'AAACUXic1ZBLSsNQGIW/FkQpDtxIfdXXwJHiQPBVKHQY2mpqStKWJNahLlBcgzuJXxJayRL84d57zvnfF9Z2+VEURQ1bP2utRdNK3m4q/c/GC1t/zm3PDl1ClqzEu+IxI3ImvMr35HMWBLyrRurQUVuSqs5k3xwYuSDhRZRx4X1l7Fgei599MzOn1snkU3PL82bNskckjo3JK+9KlKqFnkk1R2TtuZ7UjLpCjboccW63E07pcex7yJne0PjUaUZV9yHXPHLPE3fcMOBW9qA+c4Zgs0VgfOKGPaeu/6PcPxZ//cvtEmvk3oG+ofn7m320XxM0WlQ=' '-bridge_url' '172.17.220.8:45461' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw3b/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw3b/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_MW3.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw3b/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW3_OFF_BY_ONE /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.P3_COMMIT_BOUNDARY }
report -summary
exit
