# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-16 15:24:33 CST
# hostname  : Practical_Training.(none)
# pid       : 2426845
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34691' '-style' 'windows' '-exitonerror' '-data' 'AAACM3ic1ZFJCsJQEERLQRRx4UVUBEdwpbgUFXQtTomROJA4LPVknsWbxPd/cMgRbOh0VfX0m0hv69yiKIph6vnWUkqa4emkMr4nopT5JrN4TiU5OuoCLoAXmuukpTbwInyvg2a6onroUh7tqAB1C3uoQuVBO61BoVp8u9Qu4D54RQzpdJkTwl16jZ+ZaXZ4YJ+ak81eQAGagy/tOzxm78kEdMQTYlRSVU221Wysq62G3e1QH/Caud0+oq6noQagqSbqo23ZP/u5wNxv7vX/8pr4z5U/F2AvZ41U9g==' '-bridge_url' '172.17.220.8:38383' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/formal/P-COMPUTE/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/formal/P-COMPUTE/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/formal/P-COMPUTE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/formal/P-COMPUTE/jg_proj/.tmp/.postCmds.tcl'
# P-COMPUTE FPV Tcl — R-CMD-ATOMIC / R-EXACTLY-ONCE / R-SRC-ID-REMAP
# verif_candidate_id: VER-C-7B25057F1306  partition: P-COMPUTE
# Clock/Reset: clk_sys+clk_gpgpu (500MHz); rst_sys_n / rst_gpgpu_n async_assert_sync_release

analyze -sv09 {/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/src/wp_compute_sva.sv}
elaborate -top wp_compute_sva
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n}
reset -expression {!rst_gpgpu_n}
get_design_info
prove -all
report -summary
report -property
