#include <cstdint>

#include "Vcbb_stream_router_tb_top.h"
#include "cbb_test_utils.hpp"

int main(int argc, char** argv) {
  const std::string name = "stream_router";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_stream_router_tb_top dut{&context};
    int covered = 0;
    constexpr int planned = 6;

    dut.mux_valid_i = 0x7;
    dut.mux_data_flat_i = 0x333322221111ULL;
    dut.mux_sel_i = 1;
    dut.mux_ready_i = 1;
    dut.demux_valid_i = 0;
    dut.demux_ready_i = 0x7;
    dut.demux_data_i = 0;
    dut.demux_route_i = 0;
    dut.eval();
    cbb_check(dut.mux_valid_o && dut.mux_data_o == 0x2222,
              "Stream mux selected wrong payload");
    cbb_check(dut.mux_ready_o == 0x2,
              "Stream mux asserted ready on an unselected input");
    covered++;

    dut.mux_ready_i = 0;
    dut.eval();
    cbb_check(dut.mux_valid_o && dut.mux_ready_o == 0,
              "Stream mux backpressure propagation failed");
    covered++;

    dut.mux_sel_i = 3;
    dut.eval();
    cbb_check(dut.mux_error_o && !dut.mux_valid_o && dut.mux_ready_o == 0,
              "Stream mux invalid selection policy failed");
    covered++;

    dut.demux_valid_i = 1;
    dut.demux_data_i = 0xabcd;
    dut.demux_route_i = 2;
    dut.demux_ready_i = 0x7;
    dut.eval();
    cbb_check(dut.demux_valid_o == 0x4 && dut.demux_ready_o,
              "Stream demux selected wrong output");
    cbb_check(((dut.demux_data_flat_o >> 32) & 0xffffULL) == 0xabcd,
              "Stream demux payload mapping failed");
    covered++;

    dut.demux_ready_i = 0x3;
    dut.eval();
    cbb_check(!dut.demux_ready_o && dut.demux_valid_o == 0x4,
              "Stream demux backpressure propagation failed");
    covered++;

    dut.demux_route_i = 3;
    dut.eval();
    cbb_check(dut.demux_error_o && !dut.demux_ready_o &&
                  dut.demux_valid_o == 0,
              "Stream demux invalid route policy failed");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
