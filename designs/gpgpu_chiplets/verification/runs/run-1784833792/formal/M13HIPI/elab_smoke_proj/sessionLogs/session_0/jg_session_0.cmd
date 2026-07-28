# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-24 04:15:43 CST
# hostname  : Practical_Training.(none)
# pid       : 2391083
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41059' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZBbDsFQFEU3iRDxYSKIR4LEly8+JIyg8WqVaqX1+GR4YhRmUuu28egQnOb07r3P455zpbcNrnEcpzD3fGs5Zc3wfFaZ3TKnVPgGi3hJNdk66AyugBea66ilNvAq3FcgSxdUF10qox0Uom5hDzXIDLTXGhSpx39I7gLugVecEZUOfSK4Q63xEz3NHS7YI+eYRM+gEM3Gl8kcLr19IiEVaYcU1dRUl9s6eJuvq75aRG3yQ6aZJ7dPyGprpLGmeCOZycxm0WlP5g7F+tnGvIXZ3QPf/36z+mcX7AVy1FmN' '-bridge_url' '172.17.220.8:33679' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/elab_smoke_proj/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/elab_smoke_proj/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/elab_smoke.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/elab_smoke_proj/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/src/hipi_ctrl_cdc_bridge.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/formal/M13HIPI/src/fpv_m13_top.sv
elaborate -top fpv_m13_top
clock clk_hipi
clock clk_sys
reset -expression {!rst_hipi_n} -expression {!rst_sys_n}
get_design_info
puts "ELABSMOKE_OK_M13HIPI"
exit -force
