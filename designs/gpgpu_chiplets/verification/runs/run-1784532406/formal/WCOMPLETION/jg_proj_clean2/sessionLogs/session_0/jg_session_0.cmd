# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 18:49:54 CST
# hostname  : Practical_Training.(none)
# pid       : 3691888
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33165' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZFLTsJQFIY/TIjGOGAjqOBz4EjjwMQXiYlDUtBiCQJpKw51ba6AJbiT+t1WMF2CNzk9//+f5+2F1Tn7KIqigo3vldagfgLfqCu9z5qH5l9wU9uiTcychXhHPCAiZ8iLvCWfMqPPu2qiDttqc1LVsWzJnpkzXnkWZZz6PTd3IJ+In/SZlSP7ZPKRtcHe7BlmJOKJOXkZXYhStVgblnsk9p4aSa2oOlSoTYcTpx1yxAFd/T7HRmPzU7eJyumPXHDHDfdcc8kDV7Jb9bE79Ne3CJuEHSL7dn//SF5q8PUv71e95+76Fp4fMStY7g==' '-bridge_url' '172.17.220.8:38035' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_clean2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_clean2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_clean2/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition, RTL-C-0018 write self-completion adjudication.
# M14 = current working-tree dram_stack_controller.sv (sha fc077159..., under test)
# M15 = miter-validated control-equivalent storage abstraction (run-1784211569,
#       AUTHORIZED reused; over-approximates M15 read data -> a fortiori sound for
#       M14-internal write-path safety properties, which consume no M15 read data).
# Clock clk_mem; reset !rst_mem_n. Induction steering to beat the 4094 INIT depth wall
# (write-path invariants are inductive; do NOT need to reach cycle 4094).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 240s
prove -all
