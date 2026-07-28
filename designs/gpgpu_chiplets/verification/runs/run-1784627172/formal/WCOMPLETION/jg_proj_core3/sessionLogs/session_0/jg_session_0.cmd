# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 18:28:48 CST
# hostname  : Practical_Training.(none)
# pid       : 2229062
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:40051' '-style' 'windows' '-exitonerror' '-data' 'AAACR3ic1ZFLTsJQGIU/TIzGOHAjaASiDhhpHJj4IiFxSAAplFQgLeJQ1+YCXIM7Kd9tBdIleJO/95zzv3thc9qfeZ6XsPa70WpUT+B7VaXzVblhf+c80A6pE7FgJT4WD+izZMhEfiKfMafHh2qsDkdqC1LVqeyHMyPnvDESZVz5vTZ2IE/Er96ZmWPrZPKxucHerRl6xOLEmGXhXYlStUgbFnPE1p7pSc0oK5SozjmXdmtxQUMUWENvZHzqNP2i+ws3PPHAM/fc0uVO9qg+dYbedoswScga0fz7H2H/RPz9L7crX/N0u4VnDYBfWJ0=' '-bridge_url' '172.17.220.8:41427' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core3/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core3/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core3/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition, RTL-C-0019 RE-BIND (run-1784627172, lane B).
# Normalization: `default_nettype none -> wire (1-line each; same precedent as RTL-C-0009
# round run-1784211569; provenance: normalized/normalize.diff; functionally identical).
# Bound to the SEALED RTL-C-0019 dram_stack_controller.sv (src sha 2443ba09) and the
# RTL-C-0019 re-derived M15 abstraction (Stage-A/Stage-B scheduler preserved bit-identical).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
