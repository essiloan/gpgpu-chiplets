# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 19:47:40 CST
# hostname  : Practical_Training.(none)
# pid       : 3773823
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:36259' '-style' 'windows' '-exitonerror' '-data' 'AAACV3ic1ZFJTsNAEEVfkBAIseAiYZ4WrEAskBglJJZWEnBwZOLIDmEJB2TJAbiJee1WEvkIlNSu/39V1+CGuZ191nUdYed3rnVoW+ArbeXhq+VhdRlc86zTJWXCTLwp7tNjyoBX+ZZ8TEHCh2qmDhtqE0rVkeybHTML3ngRVZz6PTe3L8/Fz/rKm0PrVPKhd8N5t2bokYlzc6ZNdCYq1VLPoJkjs/bYSOmNWCGiLnuc2O2QIw7Y1+9ybDQ1v3SaXtP9iQvuuOGeay555Ep2qz5yhmSxRdJskDtr/Bth+1z88y93i2+53KmwZphge7GX9gdjtVw/' '-bridge_url' '172.17.220.8:36621' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_hold/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_hold/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv_holdouts.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_hold/.tmp/.postCmds.tcl'
# fpv_holdouts.tcl -- focused induction-only prove of the 4 starved holdouts:
#   P4_CREDIT_CONSERVATION, P7_SAT[*], A_NO_MW2_COLLISION, A_NO_MW4_DUEFULL.
# No covers in scope -> deep BMC cannot starve these inductive assertions.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 600s
prove -property { wp_wcompletion_fpv_top.P4_CREDIT_CONSERVATION }
