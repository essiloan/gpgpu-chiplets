#!/home/s8/Babel/.venv/bin/python
"""Run testbench generation from template and configuration.

Dispatches on `config['engine']`:
  - `xcelium`  (default) -> SystemVerilog TB  (`tb_<top>.sv`), consumed by bb-invoke-xcelium.
  - `verilator`          -> C++ TB           (`tb_<top>.cpp`), consumed by bb-invoke-verilator
                            (the IMC-free coverage path; real line/branch/toggle coverage).

Both paths share `_collect_ports` so the generated TB is aligned to the DUT interface declared
in MAS / rtl_artifact. The generated TB is a *compilable skeleton* (the agent specializes
stimulus + functional accounting before sign-off), mirroring the SV smoke skeleton.
"""
import json, sys
from pathlib import Path
from datetime import datetime, timezone

CLK_NAMES = {"clk", "clk_sys", "clock"}
RST_NAMES = {"rst_n", "reset_n", "rst", "reset"}
INPUT_DIRS = {"input", "in"}


def _collect_ports(config: dict) -> list:
    """Collect DUT port descriptors from config interfaces/ports.

    Returns a list of {name, direction, width} dicts. Supports either a flat
    config['ports'] list or config['interfaces'] = [{ports: [...]}, ...].
    """
    ports = []
    seen = set()

    def add(p):
        if not isinstance(p, dict):
            return
        name = p.get("name")
        if not name or name in seen:
            return
        seen.add(name)
        ports.append({
            "name": name,
            "direction": (p.get("direction") or "input").lower(),
            "width": int(p.get("width", 1) or 1),
        })

    for p in config.get("ports", []) or []:
        add(p)
    for iface in config.get("interfaces", []) or []:
        if isinstance(iface, dict):
            for p in iface.get("ports", []) or []:
                add(p)
    return ports


def _decl(width: int) -> str:
    return "logic" if width <= 1 else f"logic [{width - 1}:0]"


# --------------------------------------------------------------------------- SV
def _gen_sv_tb(config: dict, top: str, ports: list, output: Path) -> Path:
    """Existing SystemVerilog smoke skeleton (engine=xcelium). Unchanged behavior."""
    clk_names, rst_names = CLK_NAMES, RST_NAMES

    extra_decls = []
    conns = [".clk(clk)", ".rst_n(rst_n)"]
    for p in ports:
        name = p["name"]
        if name in clk_names:
            if name != "clk":           # clk already wired by the .clk(clk) seed
                conns.append(f".{name}(clk)")
            continue
        if name in rst_names:
            if name != "rst_n":         # rst_n already wired by the .rst_n(rst_n) seed
                conns.append(f".{name}(rst_n)")
            continue
        extra_decls.append(f"  {_decl(p['width'])} {name};")
        conns.append(f".{name}({name})")
    seen_c = set()
    conns = [c for c in conns if not (c in seen_c or seen_c.add(c))]

    decls_block = ("\n".join(extra_decls) + "\n") if extra_decls else ""
    conn_block = ",\n    ".join(conns)

    tb_content = f"""// Auto-generated testbench for {top}
// Generated: {datetime.now(timezone.utc).isoformat()}
`timescale 1ns/1ps

module tb_{top};
  // Clock and reset
  logic clk;
  logic rst_n;
{decls_block}
  initial clk = 0;
  always #{config.get('clock_period_ns', 10)/2} clk = ~clk;

  initial begin
    rst_n = 0;
    repeat({config.get('reset_cycles', 10)}) @(posedge clk);
    rst_n = 1;
  end

  // DUT instantiation (all ports connected)
  {top} dut (
    {conn_block}
  );

  // Smoke run: drive reset, run cycles, then finish.
  // NOTE: no functional checking here, so we do NOT claim PASS.
  initial begin
    @(posedge rst_n);
    repeat(100) @(posedge clk);
    $display("SIM DONE: smoke run completed (no functional checks)");
    $finish;
  end
endmodule
"""
    tb_file = output / f"tb_{top}.sv"
    tb_file.write_text(tb_content)
    return tb_file


# -------------------------------------------------------------------------- C++
def _gen_cpp_tb(top: str, ports: list, output: Path) -> Path:
    """C++ testbench skeleton for engine=verilator (IMC-free coverage path).

    Produces a compilable tb_<top>.cpp aligned to the DUT ports. Verilator's generated
    V<top>.h exposes each port as a member (dut-><port>); we drive clk/rst + every input
    port. The stdout contract matches bb-invoke-verilator/parse_verilator.py:
        printf("Coverage: NN %%")   -> functional %
        (no TEST PASS/FAIL)         -> regression status 'skip' until specialized
    and coverage.dat is written via VerilatedCov::write(). Stimulus + functional
    accounting are TODO-marked for the agent to specialize.
    """
    clk_port = next((p["name"] for p in ports if p["name"] in CLK_NAMES), None)
    rst_port = next((p["name"] for p in ports if p["name"] in RST_NAMES), None)
    in_ports = [p for p in ports
                if p["direction"] in INPUT_DIRS
                and p["name"] not in CLK_NAMES
                and p["name"] not in RST_NAMES]

    if clk_port:
        tick_body = (f"        dut->{clk_port} = 0; dut->eval();\n"
                     f"        dut->{clk_port} = 1; dut->eval();\n")
    else:
        # Combinational / no-clock DUT: just double-eval to advance event order.
        tick_body = "        dut->eval(); dut->eval();\n"

    init_lines = []
    if clk_port:
        init_lines.append(f"    dut->{clk_port} = 0;")
    if rst_port:
        init_lines.append(f"    dut->{rst_port} = 0;   // TODO: confirm polarity (active-low assumed)")
    for p in in_ports:
        init_lines.append(f"    dut->{p['name']} = 0;")
    init_block = "\n".join(init_lines)

    rst_release = f"    dut->{rst_port} = 1;\n" if rst_port else ""

    sweep_lines = []
    for p in in_ports:
        w = p["width"]
        if w <= 16:
            mask = (1 << w) - 1
            sweep_lines.append(
                f"        dut->{p['name']} = (i & 0x{mask:X});   // TODO: meaningful stimulus per plan")
        else:
            sweep_lines.append(
                f"        dut->{p['name']} = 0;                  // TODO: wide input -- drive per plan")
    sweep_block = ("\n".join(sweep_lines) + "\n") if sweep_lines else ""

    note_clk = clk_port or "clk"
    note_rst = rst_port or "rst_n"

    content = f"""// Auto-generated Verilator C++ testbench for {top}
// Engine: verilator (IMC-free coverage path). Specialize the TODO stimulus + functional
// accounting before sign-off. Contract: bb-invoke-verilator/assets/tb_template.cpp.
// Detected ports: clk={note_clk} rst={note_rst} driven_inputs={len(in_ports)}
// Generated: {datetime.now(timezone.utc).isoformat()}

#include "V{top}.h"
#include "verilated.h"
#include "verilated_cov.h"
#include <cstdio>

int main(int argc, char** argv) {{
    Verilated::commandArgs(argc, argv);
    V{top}* dut = new V{top};

    auto tick = [&]() {{
{tick_body}    }};

{init_block}
    tick(); tick();              // reset assertion
{rst_release}
    // TODO: replace with directed / constrained-random stimulus hitting every FTP + cover bin.
    // Generic smoke sweep below only exercises low bits so line/branch/toggle are non-trivial.
    for (int i = 0; i < 16; i++) {{
{sweep_block}        tick();
    }}

    // TODO: replace the placeholder with real functional-coverage accounting
    // (covergroup-equivalent). parse_verilator.py reads "Coverage: NN %%" for functional.
    printf("Coverage: 0.0 %%\\n");          // functional placeholder -- SPECIALIZE
    printf("SMOKE RUN: generated skeleton, no functional checks yet\\n");

    dut->final();
    VerilatedCov::write("coverage.dat");   // MUST be called for coverage collection
    delete dut;
    return 0;
}}
"""
    tb_file = output / f"tb_{top}.cpp"
    tb_file.write_text(content)
    return tb_file


# ------------------------------------------------------------------------ driver
def run(config_path: str, output_dir: str) -> dict:
    with open(config_path) as f:
        config = json.load(f)
    output = Path(output_dir)
    output.mkdir(parents=True, exist_ok=True)

    top = config.get("top_module", "dut")
    ports = _collect_ports(config)
    engine = config.get("engine", "xcelium")

    if engine == "verilator":
        tb_file = _gen_cpp_tb(top, ports, output)
        tb_language = "cpp"
    else:
        tb_file = _gen_sv_tb(config, top, ports, output)
        tb_language = "sv"

    return {"status": "complete", "testbench": str(tb_file),
            "top_module": top, "engine": engine, "tb_language": tb_language,
            "ports_connected": len(ports)}


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <config.json> <output_dir>", file=sys.stderr)
        sys.exit(1)
    print(json.dumps(run(sys.argv[1], sys.argv[2]), indent=2))
