# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 21:04:17 CST
# hostname  : Practical_Training.(none)
# pid       : 3922630
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:46709' '-style' 'windows' '-exitonerror' '-data' 'AAACR3ic1ZHLTsJQFEUXJkRjGPAj+MTHwJHGgYmiJCYOG0CLJRVIizjUz+Mz/JO62iuYfoI3OT177/O6pxfW5+KzKIoAG99rrUH9lHyrrvS/ah6af8FtbYcOMXOW4pZ4yIAFI17lbfmUGREfqok67KrNyVQnshX7Zs5440WUc+730tyhPBU/63Mrx/bJ5WNrS3u3ZzkjEafmLKroUpSpxdqoukdi76mRzIrQIaAOh5w5rcsJxxzpDzg1GpufeZtBNf2JK+6544FbrnnkRtZTn3iHaLNFZFX8+yfKzdN/u1d4x7DP3mYXzw9uyliu' '-bridge_url' '172.17.220.8:45857' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_ff/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_ff/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv_ff.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_ff/.tmp/.postCmds.tcl'
# fpv_ff.tcl -- FAST-FORWARD INIT model (INIT threshold 12'hFFE->12'h00E in both
# M14 & M15; write-path bisimulation, see normalize.diff.md). Bound to fc077159 logic.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri B}
set_prove_per_property_time_limit 180s
prove -all
