# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-22 02:12:58 CST
# hostname  : Practical_Training.(none)
# pid       : 3811809
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33943' '-style' 'windows' '-exitonerror' '-data' 'AAAB/3iczZE7DsIwEEQHJCSEuAqET0ORClooQPQWCX8FEoVPC0ei5DjcJDzbElFugK3NzHh3vSNHsqtGhI+iKOTlx6PCmqrL6nr1ZP6soNQok5Y21dFWme7wNjzSSlfF2qNb6Ey5Uh1RLwWcpjppA7toxHdMdYRO4GvwooN2OoMBmLm4ybj7DvCEmqvL5qDtisHcsZn6GlKbU+OnGi201BQXE6LHHlAT4Dclf2K27Tsyxfx8GucjYuoOz+8/9exf3KB9f+m5614/8T/oC9p8Tbs=' '-bridge_url' '172.17.220.8:46399' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/jg_proj_debug/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/jg_proj_debug/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/fpv_m13_debug.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/jg_proj_debug/.tmp/.postCmds.tcl'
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
