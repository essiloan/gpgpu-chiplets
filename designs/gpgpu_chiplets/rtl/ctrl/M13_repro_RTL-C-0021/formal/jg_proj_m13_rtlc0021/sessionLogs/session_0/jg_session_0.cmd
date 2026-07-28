# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-22 03:00:01 CST
# hostname  : Practical_Training.(none)
# pid       : 4075653
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:42925' '-style' 'windows' '-exitonerror' '-data' 'AAACAXiczZE5DsIwEEUfSEgIcRUIS0ORClooQPQRhC0okCgsLRyIM3AWbhK+bSUoN8DW5P8/i2fsgFk1mf/I8xwnPw7xa1SX0fWqZ/6sIDR+QUObdNiRchdvi69ZcSXkIN2STslIOEq98eRNOLEVuzDSd6zstXQsvhFeiNhzFnrC1NqNwJ4XicfKudpoJjRVoTCzbEafoXIz5biuAQuWTDXFRNbTHijH07yJ4if1NnVHdQnKOQP5i3NMh7Csg9ef3sC9fzF5175/7H7RF+BDTPg=' '-bridge_url' '172.17.220.8:44569' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/jg_proj_m13_rtlc0021/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/jg_proj_m13_rtlc0021/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/fpv_m13.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/jg_proj_m13_rtlc0021/.tmp/.postCmds.tcl'
# fpv_m13.tcl -- JasperGold FPV for hipi_ctrl_cdc_bridge (M13) PRE-SEAL Task 1.
#
# Proves P2 + checks P1 (load-bearing for M5 EQUIVALENT_MUTANT question) +
# P3a/P3b covers. Two async clocks (clk_hipi, clk_sys). Reset per domain.
# Engine mode {Hp N Tri}, per-property time limit 120s, no over-constraints
# beyond AXI-Lite legal stability + downstream B/R legal stability.

# Analyze the FIXED M13 DUT (frozen bytes 26f0f306...) + FPV top
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/src/fpv_m13_top.sv

elaborate -top fpv_m13_top

# Two primary async clocks; reset expressions bound to the two domains in
# declaration order (clk_hipi first, clk_sys second). P1/P2 are clk_hipi-only
# properties; the rsp mailbox / sys FSM need clk_sys reset to release cleanly
# so the response path is non-vacuously satisfiable.
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}

get_design_info

# Engine: Hp (high-performance) + N (new propagation engine) + Tri (triggers).
# Per-property budget 120s -- these properties are shallow.
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s

prove -all
report -summary -results -file /home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/logs/fpv_summary.txt
