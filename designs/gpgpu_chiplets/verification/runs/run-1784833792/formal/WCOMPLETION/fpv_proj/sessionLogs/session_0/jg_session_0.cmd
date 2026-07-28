# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 04:36:30 CST
# hostname  : Practical_Training.(none)
# pid       : 2493087
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:46617' '-style' 'windows' '-exitonerror' '-data' 'AAACPXic1ZDLSsNQFEVXBVGkA3+kFq1QBUcVB4X6gkKHpQ9TI+mDpK1D/TbxQ/yTuG5C1XyCJ5zcvfd53XNhZ1dveZ6XsPa102pULfC9qvL4Xjlh/zd4oB/SIGLFVlwXjxmxZsKz/Fi+YMmQV9VYHY7UVqSqL7JPmmYumfMkyrjw3zF3LE/EU8/Mypl9MvnM2uAbe4YZsTgxZ11Et6JULdInxT1iey+MpFaUHUrU4JS20871ll+bS86MRuan3mZUTB9wzT23PNDjhj5d2V2RFfYd/tkjvELYOhF//OOdTn620L4B+5NW4Q==' '-bridge_url' '172.17.220.8:42337' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/fpv_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/fpv_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/fpv_proj/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition on RTL-C-0030 canonical bytes (run-1784833792, formal lane).
# Bound to RTL-C-0030 dram_stack_controller.sv (sha 27c5fe93) + dram_stack_blackbox.sv (b6e64603)
# + AUTHORIZED control-equivalent storage-data M15 abstraction (cut store_q data/check only;
# soundness: abs_rdata_free/abs_rcheck_free are UNCONSTRAINED inputs => conservative
# over-approximation). Induction steering {Hp N Tri} to beat the 4094 INIT depth wall.
# Per-property time limit 120s; prove -all.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
