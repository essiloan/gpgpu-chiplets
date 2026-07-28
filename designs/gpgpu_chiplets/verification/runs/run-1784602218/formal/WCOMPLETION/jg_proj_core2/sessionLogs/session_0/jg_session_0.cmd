# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 12:43:11 CST
# hostname  : Practical_Training.(none)
# pid       : 1588349
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:37359' '-style' 'windows' '-exitonerror' '-data' 'AAACR3ic1ZFLTsJQGIU/TIzGOHAjqBijDhhpHJj4wMSEIQGkUFKBtIhDXZsLcA3spH63N2C6BP/m9p5z/ncLG2t/lmUZYWO90RrULfCduvL8Vbth98+559mnScKClfhQPKDPkiET+ZF8xpweH6qpOhyoLchVp7IfToyc88ZIVHDl+9rYgTwTv3oXZo6tU8jH5obzbs3QIxVnxiwr70qUqyWeYTVHau2ZntyMWCGiJi0u7XbOBaec+bSq3onxudP0q+5dbnjigQ733PLCnexRfeoMve0WYZKQNbJK/B5h/0z8/S+3i3/zeLuF9gt3CliQ' '-bridge_url' '172.17.220.8:33413' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/jg_proj_core2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/jg_proj_core2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/jg_proj_core2/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition, RTL-C-0018 RE-DERIVATION (run-1784602218).
# Bound to the SEALED RTL-C-0018 dram_stack_controller.sv (sha 532b93dd) and the
# AUTHORIZED M15 storage-data abstraction (re-mitered for soundness this round).
# Clock clk_mem; reset !rst_mem_n; induction steering {Hp N Tri} to beat the 4094
# INIT depth wall (write-path invariants are inductive and do NOT need to reach cycle 4094).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
