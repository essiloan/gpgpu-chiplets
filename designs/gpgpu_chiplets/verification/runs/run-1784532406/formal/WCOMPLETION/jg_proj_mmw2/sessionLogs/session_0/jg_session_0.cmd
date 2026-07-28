# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:38:58 CST
# hostname  : Practical_Training.(none)
# pid       : 4081874
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33169' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZDLSsNQFEVXBVHEgT9SH1WrA0eKA8EnCB2GPkxNSdqSxHZYP9CP8E/iSmIr+QQvnHv23ud1z4X1uVoVRVHD1vdaa9E8Jd9qKi+fDQ/bf8EdbZc2IXMW4n3xgD45Q97lB/IpMwKWqpE67KnNSVUnsi+OzJyR8CbKuPS+Nncgj8UjfWbl2D6ZfGxtaR/2LGdE4ticvIouRKlaqA2rd0T2nhpJrag71KjNCRdOO+OcUzr6Y7pGQ/NTX9Ovpve44YkHnrnnllfuZI/qE98QbLYIzE/csPP7G+X28b/dLbFH7h0Y61l9uNnH8wNPqVnu' '-bridge_url' '172.17.220.8:37739' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_MW2.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw2/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW2_TSVRVALID_COMPLETES_WRITE /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.g_wprop[0].P2_TSVRVALID_NO_WRITE_CLEAR }
