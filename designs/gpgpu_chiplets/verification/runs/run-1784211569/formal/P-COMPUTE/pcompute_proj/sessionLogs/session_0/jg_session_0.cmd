# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-17 10:48:55 CST
# hostname  : Practical_Training.(none)
# pid       : 723789
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38641' '-style' 'windows' '-exitonerror' '-data' 'AAACP3ic1ZFLSsNQGIW/CkURB91IlYr1AY4Uh6KCjksfpkZiG5LYDuvKXICrcCfxuwmtzRJ64c895/zvXFif61VZljVs/a61Fs0T+F5Tefpq3ND+d+5rB3SJSFmIj8QjhhSMeZN35DPmDFiqxupwqJaSqb7Lfjgxcs4Hr6KcS783xo7kiXjinZs5tU4un5ob7NOaoUcsTowpKu9ClKlF2riaI7b2TE9mRl2hRl16XNjtjFNRjz7nXOmNjM+cZlh1fzTulgfuRS88c6eWWjnMG2Yo7DfY2ib8i7B7Iv7euc3qVzzebOD5A/dnV4Y=' '-bridge_url' '172.17.220.8:37887' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-COMPUTE/pcompute_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-COMPUTE/pcompute_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-COMPUTE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-COMPUTE/pcompute_proj/.tmp/.postCmds.tcl'
# P-COMPUTE FPV Tcl -- RTL-C-0009 RE-RUN this round (run-1784211569), not reused.
# Clocks: clk_sys + clk_gpgpu. Reset: two -expression on one reset command.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-COMPUTE/wp_compute_fpv_top.sv
elaborate -top wp_compute_fpv_top
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
