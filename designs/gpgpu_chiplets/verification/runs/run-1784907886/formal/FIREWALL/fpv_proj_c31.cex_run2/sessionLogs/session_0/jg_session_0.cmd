# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:50:29 CST
# hostname  : Practical_Training.(none)
# pid       : 4147648
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:34563' '-style' 'windows' '-exitonerror' '-data' 'AAACQXic1ZBNTsJQFIU/TAzGOHAjiESjmDjRBBMTJjJxSKBarKlAWgRmsjjjOtxJ/V4rmC7B27y+c879f7C164+iKCrY+N5qDeoW+F5dedjUbtj/czY9B7SImbMUH4nHjFgQ8SI/lk+ZMWSlmqjDodqcTPVV9kXbyBlvPItyuv5vjR3LU/GTd27mxDq5fGJuOO/WDD0ScWrMovQuRZla7InKORJrT/VkZlQVKtSiw6XdzrnitERdLvTGxmdOMyq733HPgB6P3ND3a/9uOtxtEKY4s1b1DmHvVPz5T7eK7LTmZLeH9gNLElfA' '-bridge_url' '172.17.220.8:36797' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_cex.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.postCmds.tcl'
# CEX extraction for FIREWALL ghost-artifact replay (requirement #6).
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/src/wp_firewall_fpv_top.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
# CEX extraction for each falsified property (JasperGold 2026.03 syntax)
foreach {prop} {FW_AW_NO_BYPASS FW_AR_NO_BYPASS RESET_LOCKED_DEFAULT_DENY LEGAL_ONLY_APERTURE_AFTER_COMPAT POLICY_PAYLOAD_STABILITY DENIED_REQUEST_TERMINATION LEGAL_REQUEST_PROGRESS STALE_EPOCH_REJECTION_PRIORITY} {
  if {[get_property_info wp_firewall_fpv_top.$prop -status] eq "cex"} {
    set ce [get_ce wp_firewall_fpv_top.$prop]
    puts "===== CEX for $prop (length: [get_ce_length $ce]) ====="
    set len [get_ce_length $ce]
    for {set t 0} {$t <= $len} {incr t} {
      puts [format "--- cycle %d ---" $t]
      puts "firewall_default_deny=[get_value_of -expr firewall_default_deny -at $t -in $ce]"
      puts "firewall_aperture_enable=[get_value_of -expr firewall_aperture_enable -at $t -in $ce]"
      puts "s0_awvalid=[get_value_of -expr s0_awvalid -at $t -in $ce]"
      puts "s0_awaddr=[get_value_of -expr s0_awaddr -at $t -in $ce]"
      puts "s0_arvalid=[get_value_of -expr s0_arvalid -at $t -in $ce]"
      puts "m0_awvalid=[get_value_of -expr m0_awvalid -at $t -in $ce]"
      puts "m0_arvalid=[get_value_of -expr m0_arvalid -at $t -in $ce]"
    }
  } else {
    puts "===== $prop status: [get_property_info wp_firewall_fpv_top.$prop -status] (no CEX) ====="
  }
}
