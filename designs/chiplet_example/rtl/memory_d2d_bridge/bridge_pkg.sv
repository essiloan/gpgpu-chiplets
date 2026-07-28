// SPDX-License-Identifier: Apache-2.0
//
// bridge_pkg — shared types and pure functions for memory_d2d_bridge.
//   - tl_size_to_axi_size() implements mas.md §5.2 (CON-03 fix) verbatim.
//   - error category enum + sticky BRIDGE_ERROR_STATUS helpers.

`ifndef BRIDGE_PKG_SV
`define BRIDGE_PKG_SV

package bridge_pkg;

    // ---- CON-03 fix: TL 7b size -> AXI 3b size translation ----
    // Reference: mas.md §5.2 verbatim:
    //   7'd0   -> 3'd0   // 1B
    //   7'd4   -> 3'd4   // 16B = bridge beat (default cache-line beat)
    //   7'd7   -> 3'd7   // 128B = full cache line (proxy/VIP side identical)
    //   >7     -> 3'd7   // saturate (theoretical only — TL upper bound 7)
    //   default: tl_size[2:0]
    function automatic logic [2:0] tl_size_to_axi_size(input logic [6:0] tl_size);
        logic [2:0] result;
        case (tl_size)
            7'd0:    result = 3'd0;
            7'd4:    result = 3'd4;
            7'd7:    result = 3'd7;
            default: result = (tl_size > 7'd7) ? 3'd7 : tl_size[2:0];
        endcase
        return result;
    endfunction

    // ---- bridge_error_policy categories (mas.md §5.7) ----
    typedef enum logic [2:0] {
        ERR_BRIDGE_DECODE    = 3'd0,  // bit 0
        ERR_BRIDGE_TIMEOUT   = 3'd1,  // bit 1
        ERR_HIPI_LINK_ERROR  = 3'd2,  // bit 2
        ERR_MEM_ECC_FATAL    = 3'd3,  // bit 3
        ERR_SECURITY_FAULT   = 3'd4   // bit 4  (CON-06 closed)
    } err_cat_e;

    function automatic logic [4:0] err_cat_to_bit(input err_cat_e c);
        case (c)
            ERR_BRIDGE_DECODE:   return 5'b00001;
            ERR_BRIDGE_TIMEOUT:  return 5'b00010;
            ERR_HIPI_LINK_ERROR: return 5'b00100;
            ERR_MEM_ECC_FATAL:   return 5'b01000;
            ERR_SECURITY_FAULT:  return 5'b10000;
            default:             return 5'b00000;
        endcase
    endfunction

endpackage

`endif
