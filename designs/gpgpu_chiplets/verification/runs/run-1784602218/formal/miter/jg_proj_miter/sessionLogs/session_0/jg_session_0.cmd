# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 12:46:26 CST
# hostname  : Practical_Training.(none)
# pid       : 1597210
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41263' '-style' 'windows' '-exitonerror' '-data' 'AAACO3ic1ZFbDsFAGIUPiRDxYCMuFcGDJzuwgqZKq1KXtC6PrM1K7KS+mUnRJfib6Zxz/nsrlTa/F0XhYO1VajVVzfB6VVk+KrfU+DqbnJZ6inTSFdwBrxTorFBbeBd+0FG+bqgJutRGOylD3cGeGhB51F4bUK4Z7wWxK3gKXnPnZMbUyeExueZcqGl6JOCUmLP1XkEZWsQJ7RwJtQ94MjJcBYd68jSl21gTDTXi8WzviPiMaQLbfW9nNjUHTBvTs5zc//G5b2B2Tv9qI/fXfjfpf7bA3n5dWOo=' '-bridge_url' '172.17.220.8:46365' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/jg_proj_miter/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/jg_proj_miter/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/fpv_miter.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/jg_proj_miter/.tmp/.postCmds.tcl'
# fpv_miter.tcl -- control-projection miter RE-RUN on RTL-C-0018 M15 (run-1784602218).
# Concrete M15 = RTL-C-0018 sealed dram_stack_blackbox.sv (sha 6b0e1d2d, byte-identical to
# RTL-C-0009; M15 has had NO delta since RTL-C-0009). Abstract M15 = AUTHORIZED storage-data
# abstraction. Reduced SPARSE_DEPTH=4 for both instances; LAT_PIPE_DEPTH full.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/src/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/miter/src/dram_control_projection_miter.sv
elaborate -top dram_control_projection_miter
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
prove -all
