# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 12:08:35 CST
# hostname  : Practical_Training.(none)
# pid       : 602008
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:35033' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZBNTsJQFIU/SIyGOHAjiD8kaOJEjdEBMTHRMREErCmUtIhDXZsrYAnupH6vlZougdvcvnPO/Xv3wcYuPvM8L2HjZ6M1qFvgzbry8FU7Yec/uKvv0WbCgpV4XzzkmSUjXuUH8jkJAz5UI3VoqS1IVd9kazpmJswYizLO/F+ZO5TH4hfPzMqpfTL51Nrg7/YMMyJxbM6yiK5EqdpEHxX3iOw9N5JaUXYoUZtjek7rcs5R9XWsTMyYWRum97nkiXuuuXPereyRmyIr7Duo9gh3ObU+5eTvRcILxOLvLd7vsNpC+wXE4lhc' '-bridge_url' '172.17.220.8:43237' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/fpv_proj_c30r2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/fpv_proj_c30r2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/fpv_proj_c30r2/.tmp/.postCmds.tcl'
# fpv.tcl -- LAUNCH_GATE partition on RTL-C-0030 canonical bytes (run-1784900000).
# Bound to RTL-C-0030 gpgpu_subsystem_wrapper.sv (M08 launch doorbell).
# Per-property time limit 90s. Engine: Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/normalized/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/formal/LAUNCH_GATE/src/wp_launch_gate_fpv_top.sv
elaborate -top wp_launch_gate_fpv_top
