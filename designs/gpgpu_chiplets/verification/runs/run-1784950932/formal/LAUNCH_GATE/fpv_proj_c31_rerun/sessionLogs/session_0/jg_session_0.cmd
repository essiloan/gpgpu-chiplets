# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 01:00:54 CST
# hostname  : Practical_Training.(none)
# pid       : 22392
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:43911' '-style' 'windows' '-exitonerror' '-data' 'AAACUXic1ZBLSgNBFEVPBFEkAzcSPygxghMV0YEIghk3SUzHljYJ3TEOdW2uwqE7aU9Vm0gvwYJXde99/4LVOXuvqqqGre+V1qJ5At9oKvcfjRc2/5xb2jYdUuYsxW3xkAELRjzJd+VTZiS8qWbqsKM2p1B9ln2xb+SMF8aikp73hbFDeS5+9C3NnFinlE/MDfZqzdAjE+fGLKJ3KSrUUm0U58isPdVTmFFXqFGHQ07sdswpBxH16OpNjS+cZhC733JOnzsuubHfteyBqxgV9k3We4RZjqyYyMe/HeqfCT+Riz//8Z576y08P0KiWoY=' '-bridge_url' '172.17.220.8:44515' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv_proj_c31_rerun/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv_proj_c31_rerun/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/fpv_proj_c31_rerun/.tmp/.postCmds.tcl'
# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0031 canonical bytes (run-1784907886).
# Bound to RTL-C-0031 gpgpu_subsystem_wrapper.sv (M08 launch doorbell). C31 fix: db_wg_id is
# listed LAST in db_bundle_sys so it occupies db[31:0], matching the LSB-first unpacker.
# The stale C30 order (db_wg_id FIRST = MSB end) was the wg_id packing defect; the 2 prior CEX
# at bound 3 (engine N) ran against those stale C30 bytes and are INVALID for RTL-C-0031.
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
