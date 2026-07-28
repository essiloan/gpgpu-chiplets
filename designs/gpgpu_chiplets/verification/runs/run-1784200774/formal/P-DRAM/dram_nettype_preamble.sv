// dram_nettype_preamble.sv
// Sets default_nettype wire so that 'input logic' ports in the DRAM RTL
// (dram_stack_blackbox.sv, dram_stack_controller.sv) are accepted by
// JasperGold -sv09 mode (VERI-1906 workaround — RTL is read-only).
// This file is analyzed BEFORE each DRAM module file.
`default_nettype wire
