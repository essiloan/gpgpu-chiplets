// SPDX-License-Identifier: Apache-2.0
// WP-SYS DUT instantiation helper. One macro that wires gpgpu_chiplet_top
// with the package-level port set defined in tb_sys_pkg.svh.
//
// Each E2E TB does:
//   `include "tb_sys_pkg.svh"
//   `include "sys_dut_bind.svh"
//   `SYS_INSTANTIATE_DUT
//
// This guarantees every E2E binds the same RTL-C-0030 top so the SVA bind
// (sys_e2e_sva) and hierarchical observations resolve consistently.
`ifndef SYS_DUT_BIND_SVH
`define SYS_DUT_BIND_SVH

`define SYS_INSTANTIATE_DUT \
  gpgpu_chiplet_top dut ( \
      .clk_sys         (clk_sys), \
      .clk_gpgpu       (clk_gpgpu), \
      .clk_mem         (clk_mem), \
      .clk_hipi        (clk_hipi), \
      .ref_clk         (ref_clk), \
      .por_n           (por_n), \
      .io_host_req_bits(io_host_req_bits), \
      .io_host_rsp     (io_host_rsp), \
      .hipi_tx_data    (hipi_tx_data), \
      .hipi_rx_data    (hipi_rx_data), \
      .tck             (tck), \
      .tms             (tms), \
      .tdi             (tdi), \
      .tdo             (tdo), \
      .tdo_oe          (tdo_oe), \
      .irq             (irq) \
  );

`endif // SYS_DUT_BIND_SVH
