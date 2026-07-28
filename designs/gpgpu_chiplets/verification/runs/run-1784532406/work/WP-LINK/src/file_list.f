// =============================================================================
// WP-LINK file list (RTL dependencies + TB files)
// Topological: DUT leaves first, TBs last. SVA bind file optional (engine-dependent).
// =============================================================================
// --- RTL under test (read-only) ---
designs/gpgpu_chiplets/rtl/io/hipi_endpoint.sv
designs/gpgpu_chiplets/rtl/io/hipi_mem_cdc_bridge.sv
designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv

// --- SVA (optional; engines may skip via filter) ---
// designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-LINK/src/hipi_link_sva.sv

// --- Testbenches (one top per TB; do not compile all three into one image) ---
// Select the TB top via the -top flag of the runner job:
//   tb_hipi_endpoint  (M11)
//   tb_hipi_mem_cdc   (M12)
//   tb_hipi_ctrl_cdc  (M13)
