analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
set_engine_mode {Hp N Tri}
set_per_property_time_limit 60s
set_prove_no_traces 0
prove -all
report -summary
# List all properties to find the right name
set all_props [get_property_list -include {status {cex}}]
puts "ALL_CEX_PROPS: $all_props"
foreach p $all_props {
  set tids [get_property_info $p -list trace_id]
  puts "PROP=$p TRACE_IDS=$tids"
  foreach tid $tids {
    set info [get_trace_info $tid]
    puts "TRACE_INFO tid=$tid $info"
  }
}
exit -force
