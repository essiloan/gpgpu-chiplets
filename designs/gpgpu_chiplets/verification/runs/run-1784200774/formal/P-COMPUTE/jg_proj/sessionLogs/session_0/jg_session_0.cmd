# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-16 20:38:31 CST
# hostname  : Practical_Training.(none)
# pid       : 3129095
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34597' '-style' 'windows' '-exitonerror' '-data' 'AAACM3ic1ZHLDsFQFEU3iRAx8COekTAwIoaChLFUKW2qpPUY8mW+xZ/Uum08+gnOzende5/XPan0tv4tjuMU5p5vLaesGZ7PKrN75pYK32ARL6kmR0ddwBXwSpZOsrWDV+GBDlrqiuqiS2W0o0JUD/ZQg8yD9tqAIvX4DshdwX3wmjuickufCL6l1viZnmaGC/bJOSXRCyhEc3A7eYdL74BISEXaIUU1tdRlWkdtNTldToeoQ37Ia6xk+pS8oSYagxaaa4TmMX/5s4HZ3+zr/+U26Z+rfzbAXlLpVNY=' '-bridge_url' '172.17.220.8:45079' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj/.tmp/.postCmds.tcl'
# P-COMPUTE FPV Tcl -- RTL-C-0009 re-verification
# verif_candidate: run-1784200774  partition: P-COMPUTE
# Clocks: clk_sys (AXI4-Lite CSR domain) + clk_gpgpu (GPU launch FSM)
# Reset: TWO -expression flags on ONE reset command (required to cover both domains).
#        Separate reset -expression commands trigger WRS005 and only the last applies.

analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/wp_compute_fpv_top.sv
elaborate -top wp_compute_fpv_top
clock clk_sys
clock clk_gpgpu
reset -expression {!rst_sys_n} -expression {!rst_gpgpu_n}
get_design_info
prove -all
report -summary
report -results
exit
