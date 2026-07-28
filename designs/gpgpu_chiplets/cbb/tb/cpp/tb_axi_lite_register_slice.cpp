#include <cstdint>

#include "Vcbb_axi_lite_register_slice.h"
#include "cbb_test_utils.hpp"

namespace {
void tick(VerilatedContext& context, Vcbb_axi_lite_register_slice& dut) {
  dut.clk_i = 0;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 1;
  dut.eval();
  context.timeInc(1);
  dut.clk_i = 0;
  dut.eval();
}

void drive_defaults(Vcbb_axi_lite_register_slice& dut) {
  dut.decouple_i = 0;
  dut.s_aw_valid_i = 0;
  dut.s_aw_addr_i = 0;
  dut.s_aw_prot_i = 0;
  dut.s_w_valid_i = 0;
  dut.s_w_data_i = 0;
  dut.s_w_strb_i = 0;
  dut.s_b_ready_i = 0;
  dut.s_ar_valid_i = 0;
  dut.s_ar_addr_i = 0;
  dut.s_ar_prot_i = 0;
  dut.s_r_ready_i = 0;
  dut.m_aw_ready_i = 0;
  dut.m_w_ready_i = 0;
  dut.m_b_valid_i = 0;
  dut.m_b_resp_i = 0;
  dut.m_ar_ready_i = 0;
  dut.m_r_valid_i = 0;
  dut.m_r_data_i = 0;
  dut.m_r_resp_i = 0;
}

void complete_downstream_write(VerilatedContext& context,
                               Vcbb_axi_lite_register_slice& dut,
                               uint8_t response) {
  dut.m_aw_ready_i = 1;
  dut.m_w_ready_i = 1;
  tick(context, dut);
  dut.m_aw_ready_i = 0;
  dut.m_w_ready_i = 0;
  dut.eval();
  cbb_check(dut.m_b_ready_o, "AXI-Lite slice did not wait for write response");
  dut.m_b_valid_i = 1;
  dut.m_b_resp_i = response;
  tick(context, dut);
  dut.m_b_valid_i = 0;
}
}  // namespace

int main(int argc, char** argv) {
  const std::string name = "axi_lite_register_slice";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_axi_lite_register_slice dut{&context};
    drive_defaults(dut);
    dut.rst_ni = 0;
    tick(context, dut);
    tick(context, dut);
    dut.rst_ni = 1;
    tick(context, dut);

    int covered = 0;
    constexpr int planned = 7;
    dut.eval();
    cbb_check(dut.idle_o && dut.s_aw_ready_o && dut.s_w_ready_o &&
                  dut.s_ar_ready_o,
              "AXI-Lite slice did not reset to idle/ready");
    covered++;

    dut.s_aw_valid_i = 1;
    dut.s_aw_addr_i = 0x100;
    dut.s_aw_prot_i = 0x3;
    dut.eval();
    cbb_check(dut.s_aw_ready_o, "AXI-Lite slice rejected initial AW");
    tick(context, dut);
    dut.s_aw_valid_i = 0;
    dut.eval();
    cbb_check(!dut.m_aw_valid_o && !dut.m_w_valid_o,
              "AXI-Lite slice issued write before W arrived");

    dut.s_w_valid_i = 1;
    dut.s_w_data_i = 0xdeadbeefU;
    dut.s_w_strb_i = 0xf;
    dut.eval();
    cbb_check(dut.s_w_ready_o, "AXI-Lite slice rejected W after AW");
    tick(context, dut);
    dut.s_w_valid_i = 0;
    dut.eval();
    cbb_check(dut.m_aw_valid_o && dut.m_w_valid_o,
              "AXI-Lite write join did not issue complete request");
    covered++;

    const uint32_t held_address = dut.m_aw_addr_o;
    const uint32_t held_data = dut.m_w_data_o;
    tick(context, dut);
    cbb_check(dut.m_aw_valid_o && dut.m_w_valid_o &&
                  dut.m_aw_addr_o == held_address && dut.m_w_data_o == held_data,
              "AXI-Lite downstream request changed while stalled");
    dut.m_w_ready_i = 1;
    tick(context, dut);
    dut.m_w_ready_i = 0;
    dut.eval();
    cbb_check(dut.m_aw_valid_o && !dut.m_w_valid_o,
              "AXI-Lite AW/W handshakes were incorrectly coupled");
    dut.m_aw_ready_i = 1;
    tick(context, dut);
    dut.m_aw_ready_i = 0;
    dut.eval();
    cbb_check(dut.m_b_ready_o, "AXI-Lite slice did not enter B wait state");
    covered++;

    dut.m_b_valid_i = 1;
    dut.m_b_resp_i = 2;
    tick(context, dut);
    dut.m_b_valid_i = 0;
    dut.eval();
    cbb_check(dut.s_b_valid_o && dut.s_b_resp_o == 2,
              "AXI-Lite B response capture failed");
    tick(context, dut);
    cbb_check(dut.s_b_valid_o && dut.s_b_resp_o == 2,
              "AXI-Lite B response changed under backpressure");
    dut.s_b_ready_i = 1;
    tick(context, dut);
    dut.s_b_ready_i = 0;
    cbb_check(dut.idle_o, "AXI-Lite write did not return to idle");
    covered++;

    dut.s_w_valid_i = 1;
    dut.s_w_data_i = 0x12345678U;
    dut.s_w_strb_i = 0x3;
    tick(context, dut);
    dut.s_w_valid_i = 0;
    dut.decouple_i = 1;
    dut.s_aw_valid_i = 1;
    dut.s_aw_addr_i = 0x200;
    dut.s_aw_prot_i = 0;
    dut.eval();
    cbb_check(dut.s_aw_ready_o,
              "Decouple blocked the missing half of a partial write");
    tick(context, dut);
    dut.s_aw_valid_i = 0;
    complete_downstream_write(context, dut, 0);
    dut.s_b_ready_i = 1;
    tick(context, dut);
    dut.s_b_ready_i = 0;
    dut.eval();
    cbb_check(dut.idle_o, "Partial write did not drain while decoupling");
    covered++;

    dut.s_ar_valid_i = 1;
    dut.s_ar_addr_i = 0x300;
    dut.eval();
    cbb_check(!dut.s_ar_ready_o && dut.err_decoupled_o,
              "Decoupled idle slice did not block/report new access");
    dut.s_ar_valid_i = 0;
    covered++;

    dut.decouple_i = 0;
    dut.s_ar_valid_i = 1;
    dut.s_ar_addr_i = 0x444;
    dut.s_ar_prot_i = 0x5;
    tick(context, dut);
    dut.s_ar_valid_i = 0;
    dut.eval();
    cbb_check(dut.m_ar_valid_o && dut.m_ar_addr_o == 0x444,
              "AXI-Lite AR capture failed");
    tick(context, dut);
    cbb_check(dut.m_ar_valid_o && dut.m_ar_addr_o == 0x444,
              "AXI-Lite AR changed under backpressure");
    dut.m_ar_ready_i = 1;
    tick(context, dut);
    dut.m_ar_ready_i = 0;
    dut.m_r_valid_i = 1;
    dut.m_r_data_i = 0xcafebabeU;
    dut.m_r_resp_i = 0;
    tick(context, dut);
    dut.m_r_valid_i = 0;
    dut.eval();
    cbb_check(dut.s_r_valid_o && dut.s_r_data_o == 0xcafebabeU,
              "AXI-Lite R response capture failed");
    tick(context, dut);
    cbb_check(dut.s_r_valid_o && dut.s_r_data_o == 0xcafebabeU,
              "AXI-Lite R response changed under backpressure");
    dut.s_r_ready_i = 1;
    tick(context, dut);
    dut.s_r_ready_i = 0;
    cbb_check(dut.idle_o, "AXI-Lite read did not return to idle");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
