// WP-SYS integrated E2E + first-fault conservation file list
// run-1784733702 / RTL-C-0024 (sealed candidate src, NO worktree fallback)
// Frozen Ventus core (rtl/gpgpu/**, 285 files) EXCLUDED per EXC-FROZEN-GPGPU-CORE;
// the single frozen module `GPU` is substituted by the behavioral gpu_stub.sv.
// GPU stub FIRST so the elaborator binds it as the `GPU` definition.
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-SYS/src/gpu_stub.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/cbb/rtl/gpgpu_chiplets_cbb.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/clock_reset_manager.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/security_policy_agent.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/local_system_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/system_csr.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/ctrl_ingress_mux.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/axil_ctrl_fabric_1m2s.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/gpgpu_subsystem_wrapper.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/gpgpu_mem_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/io/axi_mem_fabric_2m1s.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/io/hipi_endpoint.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/io/hipi_mem_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/dram/dram_stack_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/dram/dram_stack_blackbox.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/dft/dft_scan_mbist_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/dft/multidie_stack_test_wrapper.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/mgmt/jtag_tap_debug_gateway.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0024/src/rtl/top/gpgpu_chiplet_top.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-SYS/src/ff_conservation_checker.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-SYS/src/tb_wp_sys_e2e.sv
