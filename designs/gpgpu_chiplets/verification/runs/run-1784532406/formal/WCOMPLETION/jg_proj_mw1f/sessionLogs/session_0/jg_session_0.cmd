# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:53:46 CST
# hostname  : Practical_Training.(none)
# pid       : 4110698
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:33993' '-style' 'windows' '-exitonerror' '-data' 'AAACWXic1ZDJSsNgFIW/CqJIF75I1TovXCkuBOsAgsvQRlNT0oEktkt9QNeufZP4JbGVPEJ/uLnnnDsHlu/ioyiKGrZ+llqL5iv5RlN5/Gx42PwPbmnbdIiYMRe3xQP65IS8yXflE6YELFRjddhRm5GqjmRf7Js5ZcyrKOPc76W5A3kiftFnVg7tk8mH1pb2bs9yRixOzMmr6FyUqkVaWO0R23tiJLWi7lCjDl3OnHbMCUcc6g84NRqZn7pNv5r+zBX39HjglmueuJHdqY/cIVhdEZi/sF/09zfK6xPx91reNrZH7gY9M7r6sipUy9hbXeb7Bes3XAE=' '-bridge_url' '172.17.220.8:45171' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mw1f/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mw1f/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mut_MW1_focus.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mw1f/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW1_NO_COUNTDOWN /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
assume -name no_reads {axi_arvalid == 1'b0}
set_engine_mode {Hp Tri B}
set_prove_per_property_time_limit 240s
prove -property { wp_wc_ff_top.g_wprop[0].P7_DECR }
