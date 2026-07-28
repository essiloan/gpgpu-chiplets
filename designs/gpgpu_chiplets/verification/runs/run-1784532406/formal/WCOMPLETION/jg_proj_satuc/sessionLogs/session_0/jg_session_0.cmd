# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 20:00:57 CST
# hostname  : Practical_Training.(none)
# pid       : 3796328
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41119' '-style' 'windows' '-exitonerror' '-data' 'AAACVXic1ZHLSsNQFEVXBVHEgT9S36+BI8WB4BMEh6GtpqbEtiRtHeoXip/gn8R1c0kln+CBm7P3PueeRy40dvZRVVWEnZ9G69C2wFfaysNny8PqX3DNs06XlCkL8aa4T48ZA17lW/IxExLeVTN12FCbUqiOZF/smDnhjRdRyanfc3P78lz8rC+9ObROKR96N5y5NUOPTJybM6ujC1GhlnoG9RyZtcdGCm/EChF12ePEboccccC+fpdjo6n5hdP06u5PXHDHDfdcc8kjV7Jb9ZEzJMstEuuGXnN7xv8R9s/F3/9yu/iazVZJvdf2ciftF8MWW8M=' '-bridge_url' '172.17.220.8:42715' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_satuc/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_satuc/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/fpv_sat_uc.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_satuc/.tmp/.postCmds.tcl'
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {Hp N Tri}
set_prove_per_property_time_limit 150s
prove -property { wp_wcompletion_fpv_top.g_wprop[0].P7_SAT }
