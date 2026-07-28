# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:34:51 CST
# hostname  : Practical_Training.(none)
# pid       : 4074041
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:35485' '-style' 'windows' '-exitonerror' '-data' 'AAACUXic1ZDNSsNQEIW/CqKIC1+kaq1aF64UF4K/IHQZ2trUlKQtSaxLfUDxGXyT+CWhLXkEL8ydc8783JkLq3P5WRRFDVu/K61F85R8q6k8fzU8bG+CO9oubUIWLMX74iEDcka8yQ/kM+YEfKhG6rCntiBVncp+ODJzTsJYlHHhfWXuUB6LX/WZlRP7ZPKJtaW927N8IxLH5uRVdClK1UJtVM0R2XtmJLWi7lCjNh16vnbKGV1O9MecGw3NT51mUL3e55pH7nnijhteuJU9qE+dIVhvEZifuGHHqev/KPePxd//crvEHrl3YKxvp8P1Pp4/EUxaUA==' '-bridge_url' '172.17.220.8:43791' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw1b/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw1b/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_MW1.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw1b/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW1_NO_COUNTDOWN /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {Hp Tri B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.g_wprop[0].P7_DECR }
