# Pitfall: SVA authored for Verilator --assert is not FPV-compatible

## Summary
SystemVerilog Assertion (SVA) files written for Verilator's dynamic simulation mode
(`--assert`, `--coverage`) are NOT directly usable by JasperGold FPV without
modification. This caused P-CTRL and P-LINK formal partitions to fail elaboration,
leaving R-CTRL-INGRESS and R-HIPI-REPLAY not_run in the formal campaign.

## Root cause
Verilator allows `input logic` port declarations inside SVA bind files when
`default_nettype none` is active (or when the SVA is inline). JasperGold's
`analyze` command rejects this with:
- VERI-1906: `input` port declaration in a module with `default_nettype none`
- VERI-1243: incompatible port-declaration style
- VERI-2344: syntax error in bind directive (variant)

## Fix
FPV-targeted SVA files require:
1. Use `wire` (not `input logic`) for external signal references in bind modules
2. Separate the port direction from the net type when `default_nettype none` is set:
   ```sv
   // Verilator-compatible (dynamic sim):
   bind gpgpu_subsystem_wrapper wp_ctrl_sva #(.CLK(clk)) u_ctrl_sva(.clk(clk), .rst_n(rst_n));
   module wp_ctrl_sva(input logic clk, input logic rst_n); ...

   // FPV-compatible (JasperGold):
   bind gpgpu_subsystem_wrapper wp_ctrl_fpv u_ctrl_fpv(.clk(clk), .rst_n(rst_n));
   module wp_ctrl_fpv(clk, rst_n);
     input wire clk;
     input wire rst_n;
     ...
   ```
3. Alternatively: maintain two SVA files per partition (one dynamic, one FPV) or
   use preprocessor guards (`\`ifdef JASPER_FPV / \`else / \`endif`)

## Recommendation
When a verification plan requires BOTH dynamic simulation and JasperGold FPV,
author FPV-compatible SVA (explicit wire ports) from the start. The `bba-verif-svagen`
worker should default to FPV-compatible port style with a Verilator compatibility note.

## Evidence
- designs/gpgpu_chiplets/verification/runs/run-1784175968/formal/verif_formal_report.json
  partitions P-CTRL (VERI-1906 + VERI-1137) and P-LINK (VERI-1906 + VERI-1243)
- verif_candidate_id: VER-C-7B25057F1306 / run-1784175968
