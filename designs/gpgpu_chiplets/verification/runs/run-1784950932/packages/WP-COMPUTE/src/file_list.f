// WP-COMPUTE testbench compile file list (Verilator --binary --timing --coverage).
// Order: DUT (M08 wrapper), then stub, then TB.
// Frozen GPGPU core (rtl/gpgpu/top/GPU.sv) is replaced by gpgpu_stub.sv for
// wrapper isolation under this package (TB-only; no frozen file edit).
//
// RTL-C-0031 binding (run-1784907886): M08 wrapper bound to the EXACT C31
// candidate bytes (sha256
// 57b495c775816661ff7f103a2eca1a675b74803abfb8089186aaec958a1e3f18). The C31
// fix (RTL-C-0031-FIX-M08-DBID-PACKING @ gpgpu_subsystem_wrapper.sv:305-330)
// reverses the db_bundle_sys concatenation order so db_wg_id is listed LAST and
// occupies db[31:0] — the bit-range the LSB-oriented unpacker at lines 376-394
// reads. The other 18 fields sit at the bit-ranges listed in the source
// comments. SYS-079 T5 wg_id checks are now expected to PASS EXACTLY (no
// EXPECTED-FAIL framing remains).
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/gpgpu_subsystem_wrapper.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-COMPUTE/src/gpgpu_stub.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-COMPUTE/src/tb_wp_compute.sv
