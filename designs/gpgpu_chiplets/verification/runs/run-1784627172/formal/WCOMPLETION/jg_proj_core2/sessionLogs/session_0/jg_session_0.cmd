# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-21 18:27:15 CST
# hostname  : Practical_Training.(none)
# pid       : 2225489
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39019' '-style' 'windows' '-exitonerror' '-data' 'AAACR3ic1ZFLSsNQGIW/CkWRDrqRKhZRB44UB4KPCoLD0ldqSmxLUutQ1+YCugZ3Er+bSytZghf+3HPO/86F7bn8LMsywsbPVmtQP4Hv1ZWnr9oNzT/nvnZAh4Qla3FLPGTAihGv8rZ8zoI+H6qpOhyqLclVZ7INx0YueGMiKrjwe2XsUJ6Jx96FmVPrFPKpucHerRl6pOLMmFXlXYtytUQbVXOk1p7ryc2IFSLqcMK53U45oysKrKs3MT53mkHV/YVrHrmnxx03PHMre1CfOUN/t0WYJGRNrBD/R9g/E3//y+3iax7ttvD8An+GWJw=' '-bridge_url' '172.17.220.8:33891' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core2/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core2/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/jg_proj_core2/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition, RTL-C-0019 RE-BIND (run-1784627172, lane B).
# Normalization: `default_nettype none -> wire (1-line each; same precedent as RTL-C-0009
# round run-1784211569; provenance: normalized/normalize.diff; functionally identical).
# Bound to the SEALED RTL-C-0019 dram_stack_controller.sv (src sha 2443ba09) and the
# RTL-C-0019 re-derived M15 abstraction (Stage-A/Stage-B scheduler preserved bit-identical).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784627172/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
