# CEX-classify: re-prove the 3 FIREWALL second-order properties on C31 canonical
# bytes and dump a human-readable waveform text for each CEX so it can be
# classified as RTL-valid / invalid-assumption / harness-error.
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/normalized/axi_mem_fabric_2m1s.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/src/wp_firewall_fpv_top.sv
elaborate -top wp_firewall_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
get_design_info
set_engine_mode {Hp N Tri}
set_per_property_time_limit 90s
prove -all
# For each of the 3 second-order properties, dump a text waveform of the CEX.
foreach {prop} {DENIED_REQUEST_TERMINATION LEGAL_REQUEST_PROGRESS STALE_EPOCH_REJECTION_PRIORITY} {
  set txtfile "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/logs/cex_${prop}.txt"
  if {[catch {
    visualize -violation -property wp_firewall_fpv_top.${prop} -batch -silent -no_signals
  } err]} {
    puts "===== $prop: visualize failed: $err ====="
  } else {
    catch {save_waveform -format vcd -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/logs/cex_${prop}.vcd} e2
    # Also dump signal trace to text via the visualize text view
    catch {visualize -violation -property wp_firewall_fpv_top.${prop} -batch -silent -text} e3
    puts "===== $prop: CEX text/vcd dumped ====="
  }
}
report -summary -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/logs/cex_classify_summary.txt
report -results -force -file /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/formal/FIREWALL/logs/cex_classify_results.txt
exit -force
