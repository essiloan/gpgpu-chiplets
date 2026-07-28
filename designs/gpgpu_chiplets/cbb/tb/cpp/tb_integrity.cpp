#include <cstdint>

#include "Vcbb_integrity_tb_top.h"
#include "cbb_test_utils.hpp"

int main(int argc, char** argv) {
  const std::string name = "integrity";
  try {
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vcbb_integrity_tb_top dut{&context};
    int covered = 0;
    constexpr int planned = 5;
    constexpr int data_bits = 32;
    constexpr int code_bits = 7;
    constexpr int codeword_bits = data_bits + code_bits;
    const uint32_t original = 0xa5c33c5aU;

    dut.data_i = original;
    dut.code_i = 0;
    dut.parity_i = 0;
    dut.eval();
    const uint32_t clean_code = dut.code_o;
    dut.code_i = clean_code;
    dut.parity_i = dut.parity_o;
    dut.eval();
    cbb_check(dut.corrected_data_o == original && !dut.correctable_o &&
                  !dut.uncorrectable_o && !dut.poison_o,
              "SECDED clean round trip failed");
    covered++;

    for (int bit = 0; bit < codeword_bits; ++bit) {
      uint32_t corrupt_data = original;
      uint32_t corrupt_code = clean_code;
      if (bit < data_bits) {
        corrupt_data ^= (1U << bit);
      } else {
        corrupt_code ^= (1U << (bit - data_bits));
      }
      dut.data_i = corrupt_data;
      dut.code_i = corrupt_code;
      dut.eval();
      cbb_check(dut.correctable_o && !dut.uncorrectable_o &&
                    dut.corrected_data_o == original,
                "SECDED failed exhaustive single-bit correction");
    }
    covered++;

    for (int first = 0; first < codeword_bits; ++first) {
      for (int second = first + 1; second < codeword_bits; ++second) {
        uint32_t corrupt_data = original;
        uint32_t corrupt_code = clean_code;
        for (int bit : {first, second}) {
          if (bit < data_bits) {
            corrupt_data ^= (1U << bit);
          } else {
            corrupt_code ^= (1U << (bit - data_bits));
          }
        }
        dut.data_i = corrupt_data;
        dut.code_i = corrupt_code;
        dut.eval();
        cbb_check(!dut.correctable_o && dut.uncorrectable_o && dut.poison_o,
                  "SECDED failed exhaustive double-bit detection");
      }
    }
    covered++;

    dut.data_i = original;
    dut.code_i = clean_code ^ (1U << (code_bits - 1));
    dut.eval();
    cbb_check(dut.correctable_o && dut.corrected_data_o == original,
              "SECDED overall parity-bit correction failed");
    covered++;

    dut.code_i = clean_code;
    dut.parity_i = dut.parity_o;
    dut.eval();
    cbb_check(!dut.parity_error_o, "Parity clean check failed");
    dut.parity_i = !dut.parity_o;
    dut.eval();
    cbb_check(dut.parity_error_o, "Parity error injection was not detected");
    covered++;

    cbb_finish(context, dut, name, covered, planned);
    return 0;
  } catch (const std::exception& error) {
    return cbb_fail(name, error);
  }
}
