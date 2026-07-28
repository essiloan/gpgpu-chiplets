#include <cstdint>

#include "Vcbb_req_ack_sync.h"
#include "cbb_test_utils.hpp"

namespace {
void edge_src(VerilatedContext& context, Vcbb_req_ack_sync& dut) {
  dut.clk_src_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_src_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_src_i = 0;
  dut.eval();
}

void edge_dst(VerilatedContext& context, Vcbb_req_ack_sync& dut) {
  dut.clk_dst_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_dst_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_dst_i = 0;
  dut.eval();
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "req_ack_sync";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_req_ack_sync dut{&context};
    dut.clk_src_i = 0;
    dut.clk_dst_i = 0;
    dut.rst_src_ni = 0;
    dut.rst_dst_ni = 0;
    dut.req_src_i = 0;
    dut.data_src_i = 0;
    dut.ack_dst_i = 0;
    edge_src(context, dut);
    edge_dst(context, dut);
    dut.rst_src_ni = 1;
    dut.rst_dst_ni = 1;
    edge_src(context, dut);
    edge_dst(context, dut);

    int covered = 0;
    constexpr int planned = 6;
    cbb_check(dut.ready_src_o && !dut.busy_src_o,
              "Handshake did not reset to source-ready");
    covered++;

    dut.data_src_i = 0x13579bdfU;
    dut.req_src_i = 1;
    edge_src(context, dut);
    dut.req_src_i = 0;
    dut.data_src_i = 0xffffffffU;
    cbb_check(dut.busy_src_o && !dut.ready_src_o,
              "Handshake did not enter busy state");
    covered++;

    for (int i = 0; i < 4; ++i) {
      edge_dst(context, dut);
    }
    cbb_check(dut.req_dst_o && dut.data_dst_o == 0x13579bdfU,
              "Bundled data was not held across request synchronization");
    covered++;

    for (int i = 0; i < 3; ++i) {
      edge_dst(context, dut);
      cbb_check(dut.req_dst_o && dut.data_dst_o == 0x13579bdfU,
                "Destination request/data changed before acknowledgement");
    }
    covered++;

    dut.ack_dst_i = 1;
    edge_dst(context, dut);
    dut.ack_dst_i = 0;
    bool saw_ack = false;
    for (int i = 0; i < 8; ++i) {
      edge_src(context, dut);
      saw_ack = saw_ack || static_cast<bool>(dut.ack_src_o);
    }
    cbb_check(saw_ack, "Source did not receive acknowledgement pulse");
    covered++;

    for (int i = 0; i < 5; ++i) {
      edge_dst(context, dut);
      edge_src(context, dut);
    }
    cbb_check(dut.ready_src_o && !dut.req_dst_o,
              "Four-phase handshake did not return to idle");

    dut.data_src_i = 0x2468ace0U;
    dut.req_src_i = 1;
    edge_src(context, dut);
    dut.req_src_i = 0;
    for (int i = 0; i < 4; ++i) edge_dst(context, dut);
    cbb_check(dut.req_dst_o && dut.data_dst_o == 0x2468ace0U,
              "Second transaction was lost or duplicated");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
