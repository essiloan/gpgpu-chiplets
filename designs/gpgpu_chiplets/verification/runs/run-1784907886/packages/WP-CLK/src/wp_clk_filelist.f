// WP-CLK filelist (canonical absolute paths; consumed by job_runner / self-test driver).
// DUT RTL is READ-ONLY (candidate RTL-C-0031, digest d-463c2bdeef690e42ff2d7719);
// only the TB + gpu_stub are owned by WP-CLK.
// VB-11 (run-1784900000): TB path points at THIS package's src (race-free bresp sampler).
// Repointed C30->C31 for run-1784907886 (4 of 5 WP-CLK modules byte-identical; only
// gpgpu_subsystem_wrapper.sv changed but its TB probe-surface is stable: all 10
// hierarchical-reference signals db_req_vld/gpu_busy_sync/aw_addr_csr/do_csr_write/
// b_valid_csr/db_fire_sys/aw_pend_csr/w_pend_csr/u_gpu/io_host_req_ready have identical
// occurrence counts, and the line-230 admission predicate is byte-identical).
// 4 async clock domains (clk_sys/clk_gpgpu/clk_mem/clk_hipi) are generated in the TB;
// CDC bridges covered: M09 (gpgpu<->mem), M11 (dedicated hipi CDC, in M08 datapath — not
// in this TB's direct scope), M12 (mem->sys, bundled in M09's domain), M13 (hipi->sys).
// CBB primitives (cbb_*) are pulled in via gpgpu_chiplets_cbb.sv (used by M09/M13).
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/cbb/rtl/gpgpu_chiplets_cbb.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/clock_reset_manager.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/security_policy_agent.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/gpgpu_mem_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/gpgpu_subsystem_wrapper.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-CLK/src/tb_wp_clk.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-CLK/src/gpu_stub.sv
