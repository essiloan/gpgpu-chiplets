#include <cstdint>

#include "Vcbb_sram_1p.h"
#include "cbb_test_utils.hpp"

namespace {
void tick(VerilatedContext& context, Vcbb_sram_1p& dut) {
  dut.clk_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 0;
  dut.eval();
}

void write_word(VerilatedContext& context, Vcbb_sram_1p& dut,
                unsigned address, uint32_t data, unsigned byte_enable) {
  dut.req_i = 1;
  dut.we_i = 1;
  dut.addr_i = address;
  dut.wdata_i = data;
  dut.be_i = byte_enable;
  tick(context, dut);
  dut.req_i = 0;
  dut.we_i = 0;
}

uint32_t read_word(VerilatedContext& context, Vcbb_sram_1p& dut,
                   unsigned address) {
  dut.req_i = 1;
  dut.we_i = 0;
  dut.addr_i = address;
  tick(context, dut);
  dut.req_i = 0;
  dut.eval();
  cbb_check(dut.rvalid_o && !dut.err_o, "SRAM legal read did not return valid data");
  return dut.rdata_o;
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "sram_1p";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_sram_1p dut{&context};
    dut.rst_ni = 0;
    dut.req_i = 0;
    dut.we_i = 0;
    dut.be_i = 0;
    dut.addr_i = 0;
    dut.wdata_i = 0;
    tick(context, dut);
    dut.rst_ni = 1;
    tick(context, dut);

    int covered = 0;
    constexpr int planned = 5;
    cbb_check(!dut.rvalid_o && !dut.err_o,
              "SRAM control outputs did not reset cleanly");
    covered++;

    write_word(context, dut, 2, 0x11223344U, 0xf);
    cbb_check(read_word(context, dut, 2) == 0x11223344U,
              "SRAM full-word write/read failed");
    covered++;

    write_word(context, dut, 2, 0x0000aa00U, 0x2);
    cbb_check(read_word(context, dut, 2) == 0x1122aa44U,
              "SRAM byte-enable update failed");
    covered++;

    write_word(context, dut, 2, 0xffffffffU, 0x0);
    cbb_check(read_word(context, dut, 2) == 0x1122aa44U,
              "SRAM zero-byte-enable write changed data");
    covered++;

    dut.req_i = 1;
    dut.we_i = 0;
    dut.addr_i = 15;
    tick(context, dut);
    dut.req_i = 0;
    cbb_check(dut.err_o && !dut.rvalid_o,
              "SRAM illegal-address read did not return error");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
