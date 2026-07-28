# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-17 10:32:53 CST
# hostname  : Practical_Training.(none)
# pid       : 676953
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:42149' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZFNToNQFIUPJsbGdOBGqqHRWhMnmk5NtBsggFJpgBKgdFgX5lIcuBP6vUcAWYI3ubxzzv0PUmePx6ZpWuj8dpqjsRl+NlbevkavdD4EL/CJZoqUqwZPwYF8VQr1Cb+CZ9rJ0wE1Rpcu0XIVqFvYt27I3CnVB6jUku8zuQE8Ab/zllRu6FPCN9Qa39PTzIjBCTmVjdagAi3CQ7tHTO+MSEFF26FFM7m6Z9qt5iBXd1rogWhEfsE2vp3+St5Kaz3pBZZSWYG9P/ub6821Cfjn390ydPXsnqWtMv/S66+97u/DTmEoWvk=' '-bridge_url' '172.17.220.8:38187' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutA_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutA_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/fpv_mutA.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutA_proj/.tmp/.postCmds.tcl'
# fpv_mutA.tcl — negative mutation M-A: abstract M15 with refresh-freeze guard REMOVED.
# Expected: P_DRAM_INIT_PROGRESS FALSIFIED (CEX). Short limit — CEX only.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/dram_stack_blackbox_abs_mutA.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/mutation_abs/wp_dram_fpv_mutA_top.sv
elaborate -top wp_dram_fpv_mutA_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_prove_per_property_time_limit 600s
prove -all
report -summary
report -results
exit
