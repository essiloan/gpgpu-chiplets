# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-22 05:29:46 CST
# hostname  : Practical_Training.(none)
# pid       : 763046
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:38441' '-style' 'windows' '-exitonerror' '-data' 'AAACP3ic1ZHLSsNQFEVXhaKIg/5IrYqog44UB4JPEByKrX2kpE1JYh3qtznwO/yTuG6uVfIJnnBy997ndU8Ca+u/VVUVYetrrbVoWuAbTeXuvXFC+y+4qW/RZcySlXhHPOCJkiFTeUe+IOORV9VEHbbVluSqM9knPTMz5oxEBSe+T80dyFPxs2dh5cQ+hXxibfAXe4YZiTg1p6yjK1GuNtaH9T0Sey+M5FbEDhF12efYaYcc+RywV+OelZkZc2vD9AfOuOGKWy45554L2bX6rL5D3GHkpPLnO4S9U/HHv9wq/sXd3y20b68WVzk=' '-bridge_url' '172.17.220.8:44583' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/jgproject/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/jgproject/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/jgproject/.tmp/.postCmds.tcl'
# fpv.tcl -- WCOMPLETION partition on RTL-C-0021 canonical bytes (run-1784662084, formal lane, attempt 2).
# Bound to RTL-C-0021 dram_stack_controller.sv (sha256 abbb8ad6...; byte-identical to RTL-C-0020)
# + dram_stack_blackbox.sv (b6e64603) + AUTHORIZED control-equivalent storage-data M15 abstraction.
# Per-property time limit 120s. The 924-property set includes 12 must_prove; 4 of those (P_SCHED_SINGLE_EMIT,
# P4_CREDIT_CONSERVATION, A_NO_MW2_COLLISION, A_NO_MW4_DUEFULL) are OPEN debt expected undetermined to depth ~85.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/normalized/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 120s
prove -all
