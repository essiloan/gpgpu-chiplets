# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-17 10:05:08 CST
# hostname  : Practical_Training.(none)
# pid       : 609976
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:43073' '-style' 'windows' '-exitonerror' '-data' 'AAACRXic1ZFZDsFQGIUPiRDxYCMIMSZeiFcJNtCYWpUa0hoeWZk1WIKd1HdbU5fgJn/vOeef7kml9+lewjCMYerx1lJKHsPTSWV8TdxS5pvMEjmVZGuvE7gAnmmqg+ZawYvwrXaydEZ10aU82l4+6hp2U4XKnTZaggK1+fapncE98II7oNNhTgB36DVxZKbZ4YI9ag5R9gTy0WxiHr3DZfaWjE9HPCFGJVXVYltdNVBVDTXVIWtT7/OaabR9RN1AE/U0hG0iB2aD9ePA+Dd+PfD9L91UXv/P+tHKH0+cJ/GDWR4=' '-bridge_url' '172.17.220.8:44019' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/miter_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/miter_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/miter/fpv_miter.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/miter_proj/.tmp/.postCmds.tcl'
# fpv_miter.tcl — control-projection equivalence miter (concrete-precise vs abstract M15).
# RTL-C-0009, run-1784211569 abstraction round. Reduced precise instance SPARSE_DEPTH=4.
#
# The equivalence properties are k-inductive: both instances have byte-identical control
# next-state logic fed identical inputs, so pairwise register equality is preserved step to
# step and holds at reset. They do NOT require reaching the 4094-cycle INIT depth. We steer
# the proof to the induction engines (Hp/N) rather than letting bounded BMC (B/AM) spin on
# the deep INIT reachability. This is a proof-orchestration choice; it changes NO RTL and NO
# property semantics.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM/miter/dram_control_projection_miter.sv
elaborate -top dram_control_projection_miter
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info

# Steer to induction: Hp (help/induction) + N (interpolation) prove k-inductive equivalences
# without deep BMC. Keep a bounded per-property limit.
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 1800s
prove -all
