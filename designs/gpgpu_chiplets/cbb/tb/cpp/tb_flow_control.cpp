#include "Vcbb_flow_control_tb_top.h"
#include "cbb_test_utils.hpp"

namespace {
void edge_main(VerilatedContext& context, Vcbb_flow_control_tb_top& dut) {
  dut.clk_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 0;
  dut.eval();
}

void edge_aux(VerilatedContext& context, Vcbb_flow_control_tb_top& dut) {
  dut.clk_aux_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_aux_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_aux_i = 0;
  dut.eval();
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "flow_control";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_flow_control_tb_top dut{&context};
    dut.clk_i = 0;
    dut.clk_aux_i = 0;
    dut.rst_ni = 0;
    dut.rst_aux_ni = 0;
    dut.rst_async_ni = 0;
    dut.skid_valid_i = 0;
    dut.skid_data_i = 0;
    dut.skid_ready_i = 0;
    dut.reg_valid_i = 0;
    dut.reg_data_i = 0;
    dut.reg_ready_i = 0;
    dut.credit_clear_i = 0;
    dut.credit_alloc_i = 0;
    dut.credit_alloc_id_i = 0;
    dut.credit_free_i = 0;
    dut.credit_free_id_i = 0;
    dut.pulse_src_i = 0;
    edge_main(context, dut);
    edge_aux(context, dut);
    dut.rst_ni = 1;
    dut.rst_aux_ni = 1;

    int covered = 0;
    constexpr int planned = 8;
    dut.skid_valid_i = 1;
    dut.skid_data_i = 0x1234;
    dut.skid_ready_i = 1;
    dut.eval();
    cbb_check(dut.skid_ready_o && dut.skid_valid_o && dut.skid_data_o == 0x1234,
              "Skid buffer pass-through failed");
    edge_main(context, dut);
    covered++;

    dut.skid_ready_i = 0;
    dut.skid_data_i = 0xabcd;
    edge_main(context, dut);
    dut.skid_valid_i = 0;
    dut.skid_data_i = 0xffff;
    dut.eval();
    cbb_check(dut.skid_valid_o && dut.skid_data_o == 0xabcd,
              "Skid buffer did not retain stalled payload");
    dut.skid_ready_i = 1;
    edge_main(context, dut);
    covered++;

    dut.reg_valid_i = 1;
    dut.reg_data_i = 0x55aa;
    dut.reg_ready_i = 0;
    edge_main(context, dut);
    dut.reg_valid_i = 0;
    dut.reg_data_i = 0;
    dut.eval();
    cbb_check(dut.reg_valid_o && dut.reg_data_o == 0x55aa,
              "Stream register did not retain stalled payload");
    dut.reg_ready_i = 1;
    edge_main(context, dut);
    covered++;

    dut.credit_alloc_i = 1;
    dut.credit_alloc_id_i = 1;
    edge_main(context, dut);
    dut.credit_alloc_i = 0;
    cbb_check(dut.credit_outstanding_o == 1 && !dut.credit_idle_o,
              "Credit scoreboard allocation failed");
    covered++;

    dut.credit_alloc_i = 1;
    edge_main(context, dut);
    dut.credit_alloc_i = 0;
    cbb_check(dut.credit_err_o,
              "Credit scoreboard duplicate allocation was not detected");
    covered++;

    dut.credit_clear_i = 1;
    edge_main(context, dut);
    dut.credit_clear_i = 0;
    cbb_check(!dut.credit_err_o && dut.credit_idle_o &&
                  dut.credit_outstanding_o == 0,
              "Credit scoreboard clear failed");
    covered++;

    dut.pulse_src_i = 1;
    edge_main(context, dut);
    dut.pulse_src_i = 0;
    int pulse_count = 0;
    for (int i = 0; i < 6; ++i) {
      edge_aux(context, dut);
      if (dut.pulse_dst_o) pulse_count++;
    }
    cbb_check(pulse_count == 1,
              "Pulse synchronizer did not emit exactly one destination pulse");
    covered++;

    dut.rst_async_ni = 1;
    for (int i = 0; i < 3; ++i) edge_aux(context, dut);
    cbb_check(dut.rst_sync_ni, "Reset synchronizer did not release synchronously");
    dut.rst_async_ni = 0;
    dut.eval();
    cbb_check(!dut.rst_sync_ni, "Reset synchronizer did not assert asynchronously");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
