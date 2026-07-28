# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-18 02:11:58 CST
# hostname  : Practical_Training.(none)
# pid       : 2789888
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:45367' '-style' 'windows' '-exitonerror' '-data' 'AAACP3ic1ZFLDsFQGIUPiRAxsBHEI2FgRAwFCWPxalWKpi2GrMwCrMJO6rttPLoEN/l7zzn/u1d6n+41iqIEZp5vLaP0MTybVia31C3lvs48VlBFljydwSXwUguFWmkLL8MPOmquC6qDLhXRPPmoO9hDNSKP2msDCtTh2yN2CXfBa+6ATJs6Adwm19iJmqaHA3aJCWPvGeSjWdgqnsOh9gGPT0ZSIUEV1dWmW0tNUF0NWAOvRbzPNIu4+5i4vkYagmaaaoDmUdnMa2YI6Tf/2cb8C7O7C77/3WbJK1Y/G3Be7QdXdg==' '-bridge_url' '172.17.220.8:44947' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-COMPUTE/pcompute_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-COMPUTE/pcompute_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-COMPUTE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-COMPUTE/pcompute_proj/.tmp/.postCmds.tcl'
# P-COMPUTE FPV Tcl -- RTL-C-0012 RE-RUN (run-1784311272)
# RTL scope: gpgpu_subsystem_wrapper IDENTICAL to RTL-C-0009; only dram_stack_controller.sv changed.
# Clocks: clk_sys + clk_gpgpu. Reset: two -expression on one reset command.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0012/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784311272/formal/P-COMPUTE/wp_compute_fpv_top.sv
elaborate -top wp_compute_fpv_top
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
set_prove_per_property_time_limit 1800s
prove -all
report -summary
report -results
exit
