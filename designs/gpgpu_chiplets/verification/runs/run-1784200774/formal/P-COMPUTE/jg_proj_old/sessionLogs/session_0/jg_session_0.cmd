# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-16 20:02:45 CST
# hostname  : Practical_Training.(none)
# pid       : 3006556
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41619' '-style' 'windows' '-exitonerror' '-data' 'AAACM3ic1ZHLDsFQFEU3iRAx8COekTAwIoaChLFUKW2qpPUY8mW+xZ/Uum08+gnOzende5/XPan0tv4tjuMU5p5vLaesGZ7PKrN75pYK32ARL6kmR0ddwBXwSpZOsrWDV+GBDlrqiuqiS2W0o0JUD/ZQg8yD9tqAIvX4DshdwX3wmjuickufCL6l1viZnmaGC/bJOSXRCyhEc3A7eYdL74BISEXaIUU1tdRlWkdtNTldToeoQ37Ia6xk+pS8oSYagxaaa4TmMX/5s4HZ3+zr/+U26Z+rfzbAXlLpVNY=' '-bridge_url' '172.17.220.8:44855' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/fpv.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/jg_proj/.tmp/.postCmds.tcl'
# P-COMPUTE FPV Tcl -- RTL-C-0009 re-verification
# verif_candidate: run-1784200774  partition: P-COMPUTE
# Clock/Reset: clk_sys+clk_gpgpu (compiled contract)
# Dual-clock; per-pin reset expressions (ERS040 fix from prior run)

# Step 1: Analyze RTL
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/work/WP-COMPUTE/src/gpu_stub.sv

# Step 2: Analyze SVA properties and FPV top
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/wp_compute_fpv.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-COMPUTE/wp_compute_fpv_top.sv

# Step 3: Elaborate
elaborate -top wp_compute_fpv_top

# Step 4: Clock declarations (dual-clock per compiled contract)
clock clk_sys
clock clk_gpgpu

# Step 5: Reset declarations (per-pin simple expressions — ERS040 fix)
reset -expression {!rst_sys_n}
reset -expression {!rst_gpgpu_n}

# Step 6: Design info
get_design_info

# Step 7: Prove all properties
prove -all

# Step 8: Reports
report -summary
report -property {P_DUP_FIRE_SLVERR P_DUP_FIRE_NO_SIDE_EFFECT P_BUSY_BOUNDED P_STATUS_BUSY_READS P_RSP_NONZERO_WHEN_ACTIVE P_BID_MATCHES_AWID P_RID_MATCHES_ARID P_AWVALID_STABLE P_WVALID_STABLE P_RVALID_DEASSERTS}
