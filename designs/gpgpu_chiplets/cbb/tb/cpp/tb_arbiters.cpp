#include "Vcbb_arbiters_tb_top.h"
#include "cbb_test_utils.hpp"

namespace {
void tick(VerilatedContext& context, Vcbb_arbiters_tb_top& dut) {
  dut.clk_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 0;
  dut.eval();
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "arbiters";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_arbiters_tb_top dut{&context};
    dut.rst_ni = 0;
    dut.req_i = 0;
    dut.mask_i = 0xf;
    dut.consume_i = 0;
    tick(context, dut);
    dut.rst_ni = 1;
    tick(context, dut);

    int covered = 0;
    constexpr int planned = 6;
    dut.req_i = 0xa;
    dut.eval();
    cbb_check(dut.fixed_low_gnt_o == 0x2,
              "Low-index fixed priority selected wrong request");
    covered++;
    cbb_check(dut.fixed_high_gnt_o == 0x8,
              "High-index fixed priority selected wrong request");
    covered++;

    dut.mask_i = 0x7;
    dut.eval();
    cbb_check(dut.fixed_high_gnt_o == 0x2,
              "Fixed priority mask handling is incorrect");
    covered++;

    dut.req_i = 0xf;
    dut.mask_i = 0xf;
    dut.consume_i = 1;
    for (int expected = 0; expected < 4; ++expected) {
      dut.eval();
      cbb_check(dut.rr_valid_o && dut.rr_idx_o == expected,
                "Round-robin rotation mismatch");
      cbb_check(dut.rr_gnt_o == (1U << expected),
                "Round-robin grant is not one-hot at expected index");
      tick(context, dut);
    }
    covered++;

    dut.consume_i = 0;
    dut.eval();
    const unsigned held_index = dut.rr_idx_o;
    tick(context, dut);
    cbb_check(dut.rr_idx_o == held_index,
              "Round-robin pointer moved without consume");
    covered++;

    dut.mask_i = 0x4;
    dut.consume_i = 1;
    dut.eval();
    cbb_check(dut.rr_valid_o && dut.rr_gnt_o == 0x4 && dut.rr_idx_o == 2,
              "Round-robin arbiter did not skip masked inputs");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
