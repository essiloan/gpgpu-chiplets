`default_nettype none

package cbb_ecc_pkg;
  function automatic int unsigned secded_parity_width(input int unsigned data_width);
    int unsigned parity_width;
    parity_width = 0;
    while ((1 << parity_width) < (data_width + parity_width + 1)) begin
      parity_width++;
    end
    return parity_width;
  endfunction

  function automatic int unsigned secded_ecc_width(input int unsigned data_width);
    return secded_parity_width(data_width) + 1;
  endfunction
endpackage

`default_nettype wire
