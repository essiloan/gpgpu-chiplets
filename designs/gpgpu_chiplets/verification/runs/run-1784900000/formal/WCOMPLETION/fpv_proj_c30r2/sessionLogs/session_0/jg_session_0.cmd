# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:20 CST
# hostname  : Practical_Training.(none)
# pid       : 600619
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41463' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZBbSsNQFEVXBVGkH06k1hfYgl+KH4JPKPhZbO0jkjYlqfVTx+YIHIIziesmNpIh9ISTu/c+r3surO38I8/zEjZ+1lqDugW+VVceP2snbP8Hd/RdWoxZsBI3xQOeWTJkKt+Xz0no864aqcOe2oJU9VX2TdvMhBkjUUbH/4W5A3ksfvHMrJzYJ5NPrA3+Zs8wIxLH5iyL6EqUqo31YXGPyN5zI6kVZYcStTjizGmndDmsvraViRkza8P0Jy6555YHbriix7XsrsgK+/arPcJdTqxPOf57kfACsfhrg/c7qLbQfgHd6liI' '-bridge_url' '172.17.220.8:39547' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + AUTHORIZED M15
# abstraction. Carries P1-P7/L1 + CORRECTED G_BIND/P_ALLOC_SINGLE_ARM/P_SCHED_SINGLE_EMIT.
# Per-property time limit 120s; prove -all.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
