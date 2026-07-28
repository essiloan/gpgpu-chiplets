# Prior M14/M15 formal — STALE for functional signoff (RTL-C-0019 round)
RTL-C-0019 changed BOTH M14 (dram_stack_controller.sv 532b93dd->2443ba09) AND M15
(dram_stack_blackbox.sv 6b0e1d2d->b6e64603). Therefore ALL prior formal evidence is
STALE and MUST NOT be inherited for RTL-C-0019 functional signoff:
- run-1784211569/formal/**  (RTL-C-0009 era)
- run-1784532406/formal/WCOMPLETION/**  (RTL-C-0018 write-completion, 5 rounds; G_BIND open)
- run-1784602218/formal/**  (RTL-C-0018 verification round; WCOMPLETION VERI-1216 elaboration-failed)
The RTL-C-0019 formal lane must re-bind from RTL-C-0019 bytes and re-prove. The only
carried-forward items are the OPEN typed-formal-debt labels (G_BIND, P4_CREDIT,
A_NO_MW2, A_NO_MW4) which remain open/not-proven until machine-closed this round.
