# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2026.03
# platform  : Linux 4.18.0-553.el8_10.x86_64
# version   : 2026.03 FCS 64 bits
# build date: 2026.03.26 12:48:29 UTC
# ----------------------------------------
# started   : 2026-07-20 18:35:59 CST
# hostname  : Practical_Training.(none)
# pid       : 3670213
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:41295' '-style' 'windows' '-exitonerror' '-data' 'AAACSXic1ZBLTsJgFIU/TIzGOHAjqPjCgSONAxNFSUwcNoAUSiqQFnGoi3PsGtxJ/f5WJF2Cf3J7zzn3XVi9i/eiKCrY+F5pDeov8I260v2oedhcB7e0bZrEzFmKd8V9eiwYMJbvyafMiHhTTdRhR21OpjqRfXJg5owXhqKcc7+X5vblqfhZn1s5sk8uH1kb7NWeYUYiTs1ZlNGlKFOLtUG5R2LvqZHMiqpDhZq0aDvthFOOOdIfcmY0Nj9zm145/Ykr7rnjgVuueeRG1lGfuEP0e0XYtPoL4epU/PUvb1pfE9lz6Nz9v4t8PwuXWTA=' '-bridge_url' '172.17.220.8:33531' '-proj' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_probe/sessionLogs/session_0' '-init' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_probe/.tmp/.initCmds.tcl' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/probe_sev.tcl' '-hidden' '/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/jg_probe/.tmp/.postCmds.tcl'
set_message_severity VERI-1216 warning
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_controller.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/dram_stack_blackbox_abs.sv
analyze -sv09 /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/formal/WCOMPLETION/src/wp_wcompletion_fpv_top.sv
elaborate -top wp_wcompletion_fpv_top
