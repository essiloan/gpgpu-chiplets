#!/home/s8/Babel/.venv/bin/python
"""Generate the two mutation FPV tops by swapping the DUT module names in the
abstract top. Deterministic text transform; no functional logic authored here."""
import pathlib

BASE = pathlib.Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM")
src = (BASE / "abstraction" / "wp_dram_fpv_abs_top.sv").read_text()

# M-A: mutant M15 (dram_stack_blackbox_abs -> _mutA), top renamed
ma = src.replace("dram_stack_blackbox_abs u_m15", "dram_stack_blackbox_abs_mutA u_m15")
ma = ma.replace("module wp_dram_fpv_abs_top;", "module wp_dram_fpv_mutA_top;")
ma = ma.replace("endmodule\n`default_nettype wire", "endmodule\n`default_nettype wire\n")
(BASE / "mutation_abs" / "wp_dram_fpv_mutA_top.sv").write_text(ma)

# M-B: mutant M14 (dram_stack_controller -> _mutB), top renamed
mb = src.replace("dram_stack_controller u_m14", "dram_stack_controller_mutB u_m14")
mb = mb.replace("module wp_dram_fpv_abs_top;", "module wp_dram_fpv_mutB_top;")
(BASE / "mutation_abs" / "wp_dram_fpv_mutB_top.sv").write_text(mb)

print("wrote wp_dram_fpv_mutA_top.sv and wp_dram_fpv_mutB_top.sv")
print("mutA instantiates:", "dram_stack_blackbox_abs_mutA" in ma, "| mutB instantiates:", "dram_stack_controller_mutB" in mb)
