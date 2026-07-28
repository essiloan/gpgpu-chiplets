// SPDX-License-Identifier: Apache-2.0
//
// M12b addr_decode_48to28 — translates 48b global addresses into the 28b
// address space of DRAM_AXI_VIP (C-02 fix: VIP 256MB capacity, intention
// field 250GB handled by the window map). Truncation is intentional; the
// proxy wraps any 48b address modulo MEM_SIZE_B.

`default_nettype none

module addr_decode_48to28 (
    input  logic [47:0] addr_global,
    output logic [27:0] addr_local
);

    // DRAM_AXI_VIP MEM_SIZE_B = 256 MB -> ADDR_WIDTH = 28 (parameter ADDR_WIDTH
    // computed via $clog2(268435456) == 28). We mask the low 28 bits of the
    // global address.
    assign addr_local = addr_global[27:0];

endmodule

`default_nettype wire
