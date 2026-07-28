# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-25 00:51:08 CST
# hostname  : Practical_Training.(none)
# pid       : 4151412
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41145' '-style' 'windows' '-exitonerror' '-data' 'AAACQXic1ZBNTsJQFIU/TAzGOHAjiESjmDjRBBMTJjJxSKBarKlAWgRmsjjjOtxJ/V4rmC7B27y+c879f7C164+iKCrY+N5qDeoW+F5dedjUbtj/czY9B7SImbMUH4nHjFgQ8SI/lk+ZMWSlmqjDodqcTPVV9kXbyBlvPItyuv5vjR3LU/GTd27mxDq5fGJuOO/WDD0ScWrMovQuRZla7InKORJrT/VkZlQVKtSiw6XdzrnitERdLvTGxmdOMyq733HPgB6P3ND3a/9uOtxtEKY4s1b1DmHvVPz5T7eK7LTmZLeH9gNLElfA' '-bridge_url' '172.17.220.8:44023' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_cex.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/fpv_proj_c31/.tmp/.postCmds.tcl'
# CEX extraction for FIREWALL (requirement #6) — all 8 are known cex.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/src/wp_firewall_fpv_top.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
foreach {prop} {FW_AW_NO_BYPASS FW_AR_NO_BYPASS RESET_LOCKED_DEFAULT_DENY LEGAL_ONLY_APERTURE_AFTER_COMPAT POLICY_PAYLOAD_STABILITY DENIED_REQUEST_TERMINATION LEGAL_REQUEST_PROGRESS STALE_EPOCH_REJECTION_PRIORITY} {
  if {[catch {set ce [get_ce wp_firewall_fpv_top.$prop]} err]} {
    puts "===== $prop: get_ce failed: $err ====="
  } else {
    catch {set len [get_ce_length $ce]} len_err
    if {[info exists len]} {
      puts "===== CEX $prop length=$len ====="
      for {set t 0} {$t <= $len && $t < 6} {incr t} {
        puts [format "--- cycle %d ---" $t]
        foreach {sig} {firewall_default_deny firewall_aperture_enable s0_awvalid s0_awaddr s0_arvalid m0_awvalid m0_arvalid m0_awready m0_awlen} {
          if {[catch {set v [get_value_of -expr $sig -at $t -in $ce]}]} { set v "?" }
          puts "$sig=$v"
        }
      }
    } else {
      puts "===== $prop: get_ce_length failed: $len_err ====="
    }
  }
}
exit -force
