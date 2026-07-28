# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 13:55:25 CST
# hostname  : Practical_Training.(none)
# pid       : 3591812
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33163' '-style' 'windows' '-exitonerror' '-data' 'AAACVXic1ZHNToNAFIUPJo3GuOiLIBqp1aSrdu2iblwSSkvF0EIGSpf12focLnwT/AbElkdwkjtzzj33NyN1Z3Ko67qFznfnc9Q/ll/0PfPP3isNTuIldiVXsXJV4BvwQqFKRXqHD+FbZQq0x5vgb+OtnoKP8ojLtNEKVOiJe0rkAp6Cl7wFeWuqFPA1faztqGg7JOCUmLJRK5DBF2NRM0VC7S2KIaOt0CJX9xrTzdezRnrUHchHjYk3TBM23d8004teifV+NwzOtrv92+Kaejl5mT5gX/9up2522/8BxXDbH4vIMvCg96ecH6YyW/k=' '-bridge_url' '172.17.220.8:46287' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/fpv_proj_c31r3_wcmr1_batch/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/fpv_proj_c31r3_wcmr1_batch/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/fpv_batch.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/fpv_proj_c31r3_wcmr1_batch/.tmp/.postCmds.tcl'
# WCMR1 single batch: P_ALLOC_NO_LIVE_REUSE (canonical must-prove) + 3 supporting.
# Per-property 120s. Engine Hp N Tri.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/WCMR1/src/wp_wcmr1_fpv_top.sv
elaborate -top wp_wcmr1_fpv_top
