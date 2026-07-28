# Prior formal — STALE for RTL-C-0020 functional signoff
RTL-C-0020 changed M14 (dram_stack_controller.sv 2443ba09->abbb8ad6: W/B/R FIFO gate-3
loop-bound restructure). M15 unchanged (b6e64603). ALL prior formal (run-1784211569,
run-1784532406, run-1784602218, run-1784627172) is STALE — re-bind from RTL-C-0020 bytes.
VERI-1216 is now fixed in product RTL (0 VERI-1216 on exact RTL-C-0020); the formal lane
no longer needs the B/R-FIFO VERI-1216-guard normalization, only the legitimate
parser-only default_nettype none->wire normalization. Carried OPEN debt: G_BIND,
P4_CREDIT, A_NO_MW2, A_NO_MW4. MR1 ruling pending.
