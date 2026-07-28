#!/home/s8/Babel/.venv/bin/python
"""Render testbench generation configuration from DUT parameters.

The `engine` field selects the TB language:
  - `xcelium`  -> SystemVerilog/UVM TB (tb_style: uvm), linted by xrun -lint. (default)
  - `verilator`-> C++ TB (tb_<top>.cpp), the IMC-free coverage path consumed by bb-invoke-verilator.
  - cocotb is retired by project policy; requests for tb_style=cocotb are rejected.
"""
import json, sys

VALID_ENGINES = {"xcelium", "verilator"}
RETIRED_TB_STYLES = {"cocotb"}


def render(dut_params: dict) -> dict:
    engine = dut_params.get("engine", "xcelium")
    tb_style = dut_params.get("tb_style", "uvm")
    if engine not in VALID_ENGINES:
        raise ValueError(
            f"unknown engine={engine!r}; expected one of {sorted(VALID_ENGINES)}")
    if str(tb_style).lower() in RETIRED_TB_STYLES:
        raise ValueError("tb_style=cocotb is retired; use engine=verilator for C++ TB or engine=xcelium with SystemVerilog/UVM")
    return {
        "engine": engine,
        "top_module": dut_params.get("top_module", "dut"),
        "clock_period_ns": dut_params.get("clock_period_ns", 10),
        "reset_cycles": dut_params.get("reset_cycles", 10),
        # tb_style only applies to engine=xcelium (SV); verilator always emits C++.
        "testbench_style": tb_style,
        "coverage_enabled": dut_params.get("coverage", True),
        "interfaces": dut_params.get("interfaces", []),
    }

if __name__ == "__main__":
    with open(sys.argv[1]) as f:
        params = json.load(f)
    print(json.dumps(render(params), indent=2))
