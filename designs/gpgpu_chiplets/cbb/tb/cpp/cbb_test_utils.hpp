#ifndef GPGPU_CHIPLETS_CBB_TEST_UTILS_HPP_
#define GPGPU_CHIPLETS_CBB_TEST_UTILS_HPP_

#include <cstdlib>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>

#include "verilated.h"
#include "verilated_cov.h"

inline void cbb_check(bool condition, const std::string& message) {
  if (!condition) {
    throw std::runtime_error(message);
  }
}

inline const char* cbb_coverage_path() {
  const char* path = std::getenv("CBB_COVERAGE_FILE");
  return path == nullptr ? "coverage.dat" : path;
}

template <typename Dut>
inline void cbb_finish(VerilatedContext& context, Dut& dut,
                       const std::string& name, int covered, int planned) {
  dut.final();
  VerilatedCov::write(cbb_coverage_path());
  const int percent = planned == 0 ? 0 : (100 * covered) / planned;
  std::cout << "CBB_TEST_RESULT name=" << name << " status=PASS covered="
            << covered << " planned=" << planned << "\n";
  std::cout << "Coverage: " << percent << " %\n";
  std::cout << "TEST PASS\n";
  context.statsPrintSummary();
}

inline int cbb_fail(const std::string& name, const std::exception& error) {
  std::cerr << "CBB_TEST_RESULT name=" << name
            << " status=FAIL reason=\"" << error.what() << "\"\n";
  std::cerr << "TEST FAIL\n";
  return 1;
}

#endif  // GPGPU_CHIPLETS_CBB_TEST_UTILS_HPP_
