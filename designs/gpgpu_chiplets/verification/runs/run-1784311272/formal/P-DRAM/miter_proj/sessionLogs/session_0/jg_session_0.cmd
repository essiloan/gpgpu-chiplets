# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-18 02:19:36 CST
# hostname  : Practical_Training.(none)
# pid       : 2821637
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:39549' '-style' 'windows' '-exitonerror' '-data' 'AAACRXic1ZFZDsFQGIUPiRDxYCOIIeHBC/EqwQYaU6tS2rSGR1ZmDZZgJ/Xd1tQluMnfe875p3tS6X36lziOU5h7vLWcssfwfFaZXjO3VPgmi0RJNdkKdAJXwAvNddBSG3gVvpcvS2dUF10qowUKUbewmxpU+tppDYrU4zukdgH3wCvuiE6HORHcodfEkZlmhwv2qDkk2RMoRLOJZfIOl9l7MiEd6YQU1dRUl20dtUFNtWAtsjb1Ia+ZJ9sn1I0000Bj2C5xYDZYPw6Mf+PXA9//0k3j9f+sH63+8cR5AuZjWQ4=' '-bridge_url' '172.17.220.8:41509' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter/fpv_miter.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter_proj/.tmp/.postCmds.tcl'
# fpv_miter.tcl — control-projection equivalence miter for RTL-C-0012.
# run-1784311272. Re-confirms M15 abstract/concrete equivalence under RTL-C-0012 context.
# M15 and the abstraction are UNCHANGED from RTL-C-0009; this run is the mandatory
# re-proof that the abstraction is sound for the RTL-C-0012 candidate.
#
# Engine: Hp N Tri (induction-steered — same as RTL-C-0009 miter proof).
# The equivalences are k-inductive: identical control next-state logic + identical inputs
# => pairwise register equality is preserved step-to-step. Does NOT require reaching
# the 4094-cycle INIT depth.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/normalized/dram_stack_blackbox.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/abstraction/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-DRAM/miter/dram_control_projection_miter.sv
elaborate -top dram_control_projection_miter
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
