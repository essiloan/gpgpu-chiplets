// WP-SYS file_list for RTL-C-0016 system-level integration slice
// Top: tb_wp_sys_e2e (testbench)
// Top DUTs instantiated (DEFAULT build): dram_stack_controller (M14, RTL-C-0016
//   frozen-byte), dram_stack_blackbox (M15, behavioral MEM1G_4H), system_csr (M05),
//   local_system_controller (M03), security_policy_agent (M04), and the M08
//   boundary STUB (gpgpu_subsystem_wrapper is NOT compiled by default because it
//   instantiates the frozen GPGPU core rtl/gpgpu/** — outside this package's
//   denominator and outside worker build budget). The M08 REAL path is opt-in
//   via +define+WP_SYS_M08_REAL plus designs/gpgpu_chiplets/rtl/file_list.f.
// CRITICAL: real M14+M15 path is exercised end-to-end at the system level.
//   No synthetic tagged-completion model.
designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv
designs/gpgpu_chiplets/rtl/ctrl/system_csr.sv
designs/gpgpu_chiplets/rtl/ctrl/local_system_controller.sv
designs/gpgpu_chiplets/rtl/ctrl/security_policy_agent.sv
designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv
designs/gpgpu_chiplets/rtl/dram/dram_stack_blackbox.sv
designs/gpgpu_chiplets/verification/runs/run-1784392043/packages/WP-SYS/src/tb_wp_sys_e2e.sv
