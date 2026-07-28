#include <cstdint>
#include <vector>

#include "Vcbb_async_fifo_gray.h"
#include "cbb_test_utils.hpp"

namespace {
void edge_write(VerilatedContext& context, Vcbb_async_fifo_gray& dut) {
  dut.clk_w_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_w_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_w_i = 0;
  dut.eval();
}

void edge_read(VerilatedContext& context, Vcbb_async_fifo_gray& dut) {
  dut.clk_r_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_r_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_r_i = 0;
  dut.eval();
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "async_fifo";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_async_fifo_gray dut{&context};
    dut.clk_w_i = 0;
    dut.clk_r_i = 0;
    dut.rst_w_ni = 0;
    dut.rst_r_ni = 0;
    dut.w_valid_i = 0;
    dut.w_data_i = 0;
    dut.r_ready_i = 0;
    edge_write(context, dut);
    edge_read(context, dut);
    dut.rst_w_ni = 1;
    dut.rst_r_ni = 1;
    edge_write(context, dut);
    edge_read(context, dut);

    int covered = 0;
    constexpr int planned = 4;
    cbb_check(dut.w_ready_o && !dut.r_valid_o,
              "Async FIFO reset flags are incorrect");
    covered++;

    for (uint32_t value = 10; value < 14; ++value) {
      dut.w_valid_i = 1;
      dut.w_data_i = value;
      dut.eval();
      cbb_check(dut.w_ready_o, "Async FIFO rejected legal write");
      edge_write(context, dut);
    }
    dut.w_valid_i = 0;
    dut.eval();
    cbb_check(!dut.w_ready_o, "Async FIFO did not assert full");
    covered++;

    dut.w_valid_i = 1;
    dut.w_data_i = 99;
    edge_write(context, dut);
    dut.w_valid_i = 0;
    for (int i = 0; i < 4; ++i) edge_read(context, dut);
    cbb_check(dut.r_valid_o, "Async FIFO write pointer did not synchronize");

    dut.r_ready_i = 1;
    for (uint32_t expected = 10; expected < 14; ++expected) {
      dut.eval();
      cbb_check(dut.r_valid_o && dut.r_data_o == expected,
                "Async FIFO ordering mismatch");
      edge_read(context, dut);
    }
    dut.r_ready_i = 0;
    dut.eval();
    cbb_check(!dut.r_valid_o, "Async FIFO did not become empty");
    covered++;

    for (int i = 0; i < 4; ++i) edge_write(context, dut);
    cbb_check(dut.w_ready_o,
              "Async FIFO read pointer did not return write credit");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
