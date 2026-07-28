// WP-COMPUTE testbench compile file list (Verilator --binary --timing).
// Order: DUT (M08 wrapper), then stub, then TB.
// Frozen GPGPU core (rtl/gpgpu/top/GPU.sv) is replaced by gpgpu_stub.sv for
// wrapper isolation under this package (TB-only; no frozen file edit).
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0030/src/rtl/ctrl/gpgpu_subsystem_wrapper.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-COMPUTE/src/gpgpu_stub.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-COMPUTE/src/tb_wp_compute.sv
