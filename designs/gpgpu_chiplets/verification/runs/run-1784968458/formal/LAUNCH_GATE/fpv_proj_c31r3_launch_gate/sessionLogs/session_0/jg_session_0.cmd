# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 13:51:23 CST
# hostname  : Practical_Training.(none)
# pid       : 3566833
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33843' '-style' 'windows' '-exitonerror' '-data' 'AAACYXic1ZLNasJAFIWPhWIpLvoi2kr9hW60SF1IoaDrEH+ikdRIonapz+aTuPQt0m9mUMkjOHBnzrn33D8Y6XI+9lmWOVg4XXwF5Y/hD3nPzyH3So+3YBF7UlmB1tqBS+CxfG000QL+Al8plqc/vCF+pzfxCHzUK7pYv5qBUrW4uyjH8Ag85U3Jm1Mlhc/pY2xLRdMhBEdoNja6AyX4AmxipwipvSKSkOEqOFRWVU261dRWXQ29gWpEA/QJ0/i2+0AdjfStT/Xp9wUbqmdVZtvKdYtn6q3Ji7WEne94J++6h5nlnYoJt0emb3uY+TymNXPM3Bf4B2ldXXY=' '-bridge_url' '172.17.220.8:45697' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/fpv_proj_c31r3_launch_gate/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/fpv_proj_c31r3_launch_gate/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/fpv_proj_c31r3_launch_gate/.tmp/.postCmds.tcl'
# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0031 canonical bytes (run-1784956044).
# Bound to RTL-C-0031 gpgpu_subsystem_wrapper.sv (M08 launch doorbell). C31 fix: db_wg_id is
# listed LAST in db_bundle_sys so it occupies db[31:0], matching the LSB-first unpacker.
# The stale C30 order (db_wg_id FIRST = MSB end) was the wg_id packing defect; the 2 prior CEX
# at bound 3 (engine N) ran against those stale C30 bytes and are INVALID for RTL-C-0031.
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top -bbox_m GPU
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/logs/fpv_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/LAUNCH_GATE/logs/fpv_results.txt
exit -force
