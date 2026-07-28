#include <cstdint>
#include <memory>
#include <vector>

#include "Vcbb_sync_fifo.h"
#include "cbb_test_utils.hpp"

namespace {
void tick(VerilatedContext& context, Vcbb_sync_fifo& dut) {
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
  const std::string name = "sync_fifo";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_sync_fifo dut{&context};
    dut.rst_ni = 0;
    dut.clr_i = 0;
    dut.wr_valid_i = 0;
    dut.wr_data_i = 0;
    dut.rd_ready_i = 0;
    tick(context, dut);
    tick(context, dut);
    dut.rst_ni = 1;
    tick(context, dut);

    int covered = 0;
    constexpr int planned = 6;
    cbb_check(dut.empty_o && !dut.full_o && dut.depth_o == 0,
              "FIFO reset state is not empty");
    covered++;

    for (uint32_t value = 1; value <= 4; ++value) {
      dut.wr_valid_i = 1;
      dut.wr_data_i = value;
      dut.eval();
      cbb_check(dut.wr_ready_o, "FIFO rejected a legal fill write");
      tick(context, dut);
    }
    dut.wr_valid_i = 0;
    dut.eval();
    cbb_check(dut.full_o && dut.depth_o == 4, "FIFO did not become full");
    covered++;

    dut.wr_valid_i = 1;
    dut.wr_data_i = 99;
    dut.rd_ready_i = 0;
    dut.eval();
    cbb_check(!dut.wr_ready_o, "FIFO accepted write while full and stalled");
    tick(context, dut);
    cbb_check(dut.depth_o == 4, "FIFO depth changed on blocked write");
    covered++;

    dut.wr_data_i = 5;
    dut.rd_ready_i = 1;
    dut.eval();
    cbb_check(dut.rd_valid_o && dut.rd_data_o == 1,
              "FIFO full simultaneous transfer returned wrong head");
    cbb_check(dut.wr_ready_o, "FIFO did not allow replacement write at full");
    tick(context, dut);
    cbb_check(dut.full_o && dut.depth_o == 4,
              "FIFO simultaneous read/write changed occupancy");
    covered++;

    dut.wr_valid_i = 0;
    const std::vector<uint32_t> expected = {2, 3, 4, 5};
    for (uint32_t value : expected) {
      dut.eval();
      cbb_check(dut.rd_valid_o && dut.rd_data_o == value,
                "FIFO ordering mismatch while draining");
      tick(context, dut);
    }
    dut.rd_ready_i = 0;
    dut.eval();
    cbb_check(dut.empty_o && !dut.rd_valid_o && dut.depth_o == 0,
              "FIFO did not drain to empty");
    covered++;

    dut.wr_valid_i = 1;
    dut.wr_data_i = 42;
    tick(context, dut);
    dut.wr_valid_i = 0;
    dut.clr_i = 1;
    tick(context, dut);
    dut.clr_i = 0;
    dut.eval();
    cbb_check(dut.empty_o && dut.depth_o == 0, "FIFO clear did not empty queue");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
