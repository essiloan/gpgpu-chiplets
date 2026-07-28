# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 18:10:32 CST
# hostname  : Practical_Training.(none)
# pid       : 565982
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38097' '-style' 'windows' '-exitonerror' '-data' 'AAACnXic3ZDNasJAFIWPQquIC19ERaxVoZsKCkI3deMyRGtsJFWZ+IMr+6i+SfrNxFTzCt5h5p577u9cKZO3c5IkKSxcMq6gvFi7mGc+f3Naero5S9yy6gq01QFcBc/ka6e5vrFr2Gtt5OkIG8JLFbitDOwK66ImkRv9aAGK1eMdEDvDjsBf6JjMJXVi7CW59u6paXuE4IiYnfMeQAYu4M7dHCG113gMGWmFFNXVUpduL+rr1emO6x0Qb5jGd91HGmuioaZ61wenef2p9/8DO0WbWoZ8j2kNPT3ehZvL1+m6IbuRiC0+P/x/bzn3bBbbyDZh5Q+LamlK' '-bridge_url' '172.17.220.8:33487' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/fpv_replay_drt.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/wp_firewall_replay_top.sv
elaborate -top wp_firewall_replay_top
clock u_harness.clk_mem
reset -expression {!u_harness.rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 60s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/replay_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_drt_replay/replay_results.txt
exit -force
