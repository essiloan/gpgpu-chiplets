// designs/chiplet/rtl/file_list.f
// Topologically ordered (leaves first, top modules last).
// Frozen GPGPU files (rtl/gpgpu/**) are listed in their own filelist.f and
// are pulled in separately; only the two frozen top-level wrappers (GPU.sv,
// DRAM_AXI_VIP.sv) that we directly instantiate are referenced here.
//
// Leaves: CDC primitives, package, CSR blocks, leaf datapath modules
// Mid:    bridge / endpoint / proxy modules
// Tops:   chiplet_top, memory_chiplet_top

// --- CDC / CBB primitives (leaves) ---
designs/chiplet/rtl/cbb/bb_two_ff_sync.sv
designs/chiplet/rtl/cbb/bb_sync_fifo.sv

// --- Bridge package + leaves ---
designs/chiplet/rtl/memory_d2d_bridge/bridge_pkg.sv
designs/chiplet/rtl/memory_d2d_bridge/addr_window_remap.sv
designs/chiplet/rtl/memory_d2d_bridge/width_adapter_1024_128.sv
designs/chiplet/rtl/memory_d2d_bridge/source_id_table.sv
designs/chiplet/rtl/memory_d2d_bridge/outstanding_tracker.sv
designs/chiplet/rtl/memory_d2d_bridge/bridge_error_mapper.sv
designs/chiplet/rtl/memory_d2d_bridge/bridge_csr_block.sv

// --- HIPI endpoint leaves (shared between compute and memory endpoints) ---
designs/chiplet/rtl/hipi_endpoint/hipi_csr_block.sv
designs/chiplet/rtl/hipi_endpoint/hipi_link_layer.sv
designs/chiplet/rtl/hipi_endpoint/hipi_protocol_layer.sv
designs/chiplet/rtl/hipi_endpoint/hipi_logic_phy.sv
designs/chiplet/rtl/hipi_endpoint/hipi_elec_phy_model.sv

// --- Memory proxy leaves ---
designs/chiplet/rtl/memory_proxy_model/addr_decode_48to28.sv
designs/chiplet/rtl/memory_proxy_model/proxy_csr_block.sv
designs/chiplet/rtl/memory_proxy_model/axi_burst_reshape.sv

// --- Frozen RTL black-box wrappers (instantiated by new IP; not regenerated) ---
// GPGPU frozen subtree (rtl/gpgpu/**): pulled in via a repo-root-relative
// wrapper so the full 287-module hierarchy resolves when verilator/yosys run
// from the repo root. The frozen gpgpu/filelist.f uses CWD-relative paths
// (cta/*.sv, chisel3/*.sv ...); gpgpu_rooted.f re-roots them to
// designs/chiplet/rtl/gpgpu/** WITHOUT modifying any frozen .sv source.
// gpgpu_rooted.f already lists top/GPU.sv, so no separate GPU.sv line is needed.
-f designs/chiplet/rtl/gpgpu_rooted.f
designs/chiplet/rtl/dram/DRAM_AXI_VIP.sv

// --- Mid-level: bridge / endpoint / proxy integrators ---
designs/chiplet/rtl/memory_d2d_bridge/memory_d2d_bridge.sv
designs/chiplet/rtl/hipi_endpoint/hipi_endpoint_compute.sv
designs/chiplet/rtl/hipi_endpoint/hipi_endpoint_memory.sv
designs/chiplet/rtl/memory_proxy_model/memory_proxy_model.sv
designs/chiplet/rtl/control_plane_master/control_plane_master.sv
designs/chiplet/rtl/debug_dfx_plane/debug_dfx_plane.sv

// --- Tops (last) ---
designs/chiplet/rtl/memory_chiplet_top/memory_chiplet_top.sv
designs/chiplet/rtl/chiplet_top/chiplet_top.sv
