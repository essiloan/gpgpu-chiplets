# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 22:14:54 CST
# hostname  : Practical_Training.(none)
# pid       : 4043258
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:43379' '-style' 'windows' '-exitonerror' '-data' 'AAACT3ic1ZDNTsJAFIU/TIzEuPBFEPB/4UrjgsTfxIRlA2ixpAXSVlzqA/oQvkn92gqmj+AkM/ecc+89M3dgvS4+iqKoYet7rbVorpJvNZXHz0aE7b/kjrtNh5AlK/GeeMyInAmv8n35nAUB76qROuyqLUlVZ7IvulYuSHgRZZx7Xlo7lsfiZ2Nm51SfTD61t9xvepZ3ROLYmrzKrkSpWuieVO+I9J6bSe2oHWrUoc+Ztx1zwhGHxh6nZkPrU18zqm4fcsU9tzxwwzVPDGR36jPfEGymCKxPnLD/+xvl9PG/nS3RI/cMzA11OtjM4/oBTrdZ7A==' '-bridge_url' '172.17.220.8:34517' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw1/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw1/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/mutm_MW1.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_proj_mmw1/.tmp/.postCmds.tcl'
analyze -sv09 -define MUTATION_MW1_NO_COUNTDOWN /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_controller_ffm.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/dram_stack_blackbox_abs_ff.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src_ff/wp_wc_ff_top.sv
elaborate -top wp_wc_ff_top
clock clk_mem
reset -expression {!rst_mem_n}
set_engine_mode {B}
set_prove_per_property_time_limit 700s
prove -property { wp_wc_ff_top.g_wprop[0].P7_DECR }
