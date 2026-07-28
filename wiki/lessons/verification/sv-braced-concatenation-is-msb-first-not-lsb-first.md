# SV Braced Concatenation `{a, b, c}` Is MSB-First, NOT LSB-First

**Stage:** RTL + verification (cross-stage defect)
**Date:** 2026-07-24
**Run:** run-1784900000 (RTL-C-0030 closure attempt)
**Finding-id:** RTL-C-0030-FIND-WGID-PACKING (HIGH)

## Symptom
The M08 `gpgpu_subsystem_wrapper.sv` packs 19 doorbell fields into a 349-bit
`db_bundle_sys` and later unpacks them in the clk_gpgpu domain. The unpacking
produces the WRONG values: `gpu_wg_id` reads `{gds_size[15:0], asid[15:0]}`
instead of the actual `wg_id`. All 19 fields are bit-reversed relative to the
intended layout.

## Root Cause
The packing (line 305-325):
```
wire [DB_WIDTH-1:0] db_bundle_sys = {
  db_wg_id,       // 31:0   = [31:0]      <-- comment claims LSB-first
  db_num_wf,      // 3:0    = [35:32]
  ...
  db_asid         // 15:0   = [348:333]
};
```
The inline comments claim LSB-first ordering (`db_wg_id ... // 31:0 = [31:0]`).
But SystemVerilog braced concatenation `{a, b, c}` places the FIRST listed
signal at the MSBs. So `db_wg_id` actually occupies bits [348:317] and
`db_asid` occupies bits [15:0].

The unpacking (line 371):
```
wire [31:0] gpu_wg_id = db[31:0];   // reads {gds_size[15:0], asid[15:0]}
```
This reads the LSBs assuming LSB-first packing — but those bits actually hold
the LAST two fields (`db_gds_size` and `db_asid`).

All 19 unpacking wires (lines 371-389) have the same LSB-first assumption and
are therefore all wrong.

## Why It Wasn't Caught Sooner
The prior verification rounds (run-1784833792, run-1784845705) had TB-sampling
bugs in T5 (split m3/m4 posedge loops that missed the 1-cycle
`host_req_valid && host_req_ready` handshake coincidence). The TB never reached
a clean wg_id comparison, so the bit-reversed extraction was masked. The prior
rounds mis-classified this as `architecture_input_needed` — the architecture
contract is unambiguous; the RTL implementation violates it.

The corrective T5 in run-1784900000 (merged m234 milestone loop with sticky
witnesses) properly captured the wg_id at the handshake cycle and exposed the
mismatch immediately: `gpu_wg_id = 0x20000001` instead of `0xA005`.

## Fix
Either (a) reverse the concatenation to LSB-first:
```
wire [DB_WIDTH-1:0] db_bundle_sys = {
  db_asid, db_gds_size, db_gds_base, db_pds_base, db_pds_per_wf,
  db_sgpr_per_wf, db_vgpr_per_wf, db_lds_tot, db_sgpr_tot, db_vgpr_tot,
  db_csr_knl, db_ksz_3d_2, db_ksz_3d_1, db_ksz_3d_0, db_kernel_asid,
  db_start_pc, db_wf_size, db_num_wf, db_wg_id
};
```
Or (b) change the unpacking to use MSB-first ranges:
```
wire [31:0] gpu_wg_id    = db[348:317];
wire [3:0]  gpu_num_wf   = db[316:313];
wire [5:0]  gpu_wf_size  = db[312:307];
... (recompute all 19 ranges in MSB-first order)
wire [15:0] gpu_asid     = db[15:0];
```
Both are valid; the key is that packing and unpacking must agree.

## Lessons
1. **SystemVerilog `{a, b, c}` is MSB-first** — the first-listed signal becomes
   the MSBs. Inline comments don't change this. If your field layout has comments
   claiming LSB-first, suspect this bug.
2. **A persistent TB "architecture_input_needed" framing can mask a real RTL
   packing defect.** When a TB keeps producing wrong values on a multi-field
   interface, verify the RTL packing/unpacking before assuming the contract is
   ambiguous.
3. **Test the field-extraction wiring independently** — a directed test that
   programs a unique nonzero value in EACH of the 19 CSR offsets and reads back
   the corresponding extracted wire catches this in minutes. (The prior TB only
   programmed wg_id and inferred the rest.)

## Related
- run-1784900000/packages/WP-COMPUTE/build/sim_stdout.log (DBG_FSM smoking-gun)
- memory: dont-dismiss-failing-assertions-as-tb-timing (read the RTL driver first)
