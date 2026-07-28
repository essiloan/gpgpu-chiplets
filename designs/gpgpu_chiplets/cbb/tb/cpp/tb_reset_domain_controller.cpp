#include "Vcbb_reset_domain_controller.h"
#include "cbb_test_utils.hpp"

namespace {
void tick(VerilatedContext& context, Vcbb_reset_domain_controller& dut) {
  dut.clk_ctrl_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_ctrl_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_ctrl_i = 0;
  dut.eval();
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "reset_domain_controller";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_reset_domain_controller dut{&context};
    dut.rst_ctrl_ni = 0;
    dut.por_ni = 0;
    dut.sw_reset_req_i = 0;
    dut.fault_reset_req_i = 0;
    dut.domain_idle_i = 0x3;
    dut.clock_ready_i = 0;
    dut.clear_status_i = 0;
    tick(context, dut);

    int covered = 0;
    constexpr int planned = 6;
    cbb_check(dut.reset_req_no == 0 && dut.busy_o == 0x3,
              "POR did not assert all domain reset requests");
    covered++;

    dut.rst_ctrl_ni = 1;
    dut.por_ni = 1;
    dut.clock_ready_i = 0x3;
    for (int i = 0; i < 5; ++i) tick(context, dut);
    cbb_check(dut.reset_req_no == 0x3 && dut.busy_o == 0,
              "Reset release did not honor minimum hold and clock-ready");
    covered++;

    dut.clear_status_i = 0x3;
    tick(context, dut);
    dut.clear_status_i = 0;
    cbb_check(dut.reset_status_o == 0,
              "Reset status clear did not clear sticky causes");

    dut.sw_reset_req_i = 0x1;
    tick(context, dut);
    dut.sw_reset_req_i = 0;
    cbb_check((dut.reset_req_no & 0x1) == 0 && (dut.sw_cause_o & 0x1),
              "Idle software reset was not asserted and logged");
    for (int i = 0; i < 4; ++i) tick(context, dut);
    cbb_check((dut.reset_req_no & 0x1) != 0,
              "Software reset did not release after minimum hold");
    covered++;

    dut.domain_idle_i = 0x1;
    dut.fault_reset_req_i = 0x2;
    tick(context, dut);
    dut.fault_reset_req_i = 0;
    cbb_check((dut.reset_req_no & 0x2) != 0,
              "Busy fault reset did not enter drain state");
    covered++;

    for (int i = 0; i < 6; ++i) tick(context, dut);
    cbb_check((dut.reset_req_no & 0x2) == 0 &&
                  (dut.forced_reset_o & 0x2) &&
                  (dut.fault_cause_o & 0x2),
              "Drain timeout did not force and log reset");
    covered++;

    dut.domain_idle_i = 0x3;
    for (int i = 0; i < 4; ++i) tick(context, dut);
    dut.clock_ready_i = 0x2;
    tick(context, dut);
    cbb_check((dut.reset_req_no & 0x1) == 0 &&
                  (dut.forced_reset_o & 0x1),
              "Clock loss did not force domain reset");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
