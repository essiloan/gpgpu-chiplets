# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 18:10:27 CST
# hostname  : Practical_Training.(none)
# pid       : 565483
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:43415' '-style' 'windows' '-exitonerror' '-data' 'AAACr3ic5ZDNasJAFIWPBVGKC/E9/MNWLbhpoYLgpm5cBrVGI6nKRC2u9FG76muk30yMNs/ghMmcc+49985cKV29UxzHCcz9pFpO2WX5Q1b5OGdOKX8LFthFVeVrqwO4BJ5qop1mWsLL8LU28vSNGqBLj2hbGdQV7Fd1Mjf60hwUqcv/jdwpPAR/ckY4F9SJ4Au8du+paXsE4JCcnYseQAbNZ8/cPQJqr4kYHEmFBFXVVIduT3pR253PrrdPvuE2E9e9r4FGetdYrxry1S8v9a4vsLdoUcvg96g/J+Lhb/A3joXUOl7mZOcSMsvKnbz65vyvZh21dCp2/QES7mxK' '-bridge_url' '172.17.220.8:41057' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/fpv_replay_sep_m0.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/src/wp_firewall_fpv_top_hardtie.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/wp_firewall_sep_replay_top.sv
elaborate -top wp_firewall_sep_replay_top
clock u_harness.clk_mem
reset -expression {!u_harness.rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 60s
prove -all
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/replay_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784968458/formal/FIREWALL/fpv_proj_c31r5_sep_m0_replay/replay_results.txt
exit -force
