# CEX extraction for FIREWALL using JasperGold 2026.03 visualize -violation API.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/src/wp_firewall_fpv_top.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
# Dump CEX waveforms to VCD files for off-line replay (one per falsified property)
foreach {prop} {FW_AW_NO_BYPASS FW_AR_NO_BYPASS RESET_LOCKED_DEFAULT_DENY LEGAL_ONLY_APERTURE_AFTER_COMPAT POLICY_PAYLOAD_STABILITY DENIED_REQUEST_TERMINATION LEGAL_REQUEST_PROGRESS STALE_EPOCH_REJECTION_PRIORITY} {
  set vcdfile "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/formal/FIREWALL/logs/cex_${prop}.vcd"
  if {[catch {
    visualize -violation -property wp_firewall_fpv_top.${prop} -batch -silent -no_signals
  } err]} {
    puts "===== $prop: visualize failed: $err ====="
  } else {
    # write the waveform to VCD via the waveform save command
    if {[catch {save_waveform -format vcd -file $vcdfile} err2]} {
      puts "===== $prop: waveform saved (or save failed: $err2) ====="
    } else {
      puts "===== $prop: CEX VCD written to $vcdfile ====="
    }
  }
}
exit -force
