#!/home/s8/Babel/.venv/bin/python
"""Patch WP-CLK TBs:
  * Update candidate/run_tag strings: RTL-C-0018 -> RTL-C-0021,
    run-1784602218 -> run-1784662084.
  * Inject VERILATOR_RUN_COMPLETE + exit:<rc> markers right before the
    final $finish of the top-level initial block, so the run-1784662084
    parser sees the completion token (parser is fail-closed without it).

Does NOT touch DUT behavior, marker semantics, or watchdogs. Only TB strings
+ completion token emission.
"""
from pathlib import Path
import sys

SRC = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-CLK/src")
TBS = ["tb_cdc_gpgpu_mem.sv", "tb_cdc_hipi_mem.sv", "tb_cdc_hipi_ctrl.sv", "tb_clk_rst_mgr.sv"]

# The final initial block ends with a $finish; preceded by a BB_PACKAGE display.
# We insert VERILATOR_RUN_COMPLETE + exit:<rc> BEFORE $finish so the parser sees them.
# Per parser contract, exit:0 = pass, exit:1 = fail. The TB tracks total_errors so we
# emit exit based on that variable.

# Per-TB total-error variable name (from reading the TBs)
ERR_VAR = {
    "tb_cdc_gpgpu_mem.sv": "total_errors",
    "tb_cdc_hipi_mem.sv":  "total_errors",
    "tb_cdc_hipi_ctrl.sv": "total_errors",
    "tb_clk_rst_mgr.sv":   "total_errors",
}

for tb_name in TBS:
    p = SRC / tb_name
    text = p.read_text()
    orig = text

    # 1) Update candidate/run_tag strings.
    text = text.replace("RTL-C-0018", "RTL-C-0021")
    text = text.replace("run-1784602218", "run-1784662084")
    # Also update VER-C-RTL-C-0018 -> VER-C-RTL-C-0021 if present
    text = text.replace("VER-C-RTL-C-0018", "VER-C-RTL-C-0021")

    # 2) Inject completion marker right before the final $finish.
    # The final $finish is the LAST $finish in the file, in the top-level
    # initial block that emits BB_PACKAGE. We replace the line:
    #     $finish;
    # that follows a BB_PACKAGE display with a sequence that emits the
    # completion token and conditional exit code.
    err_var = ERR_VAR[tb_name]

    # Find the last "$finish;" occurrence and the BB_PACKAGE line preceding it.
    # Pattern: ...BB_PACKAGE verdict=... errors=... ); \n    $finish;
    # Replace that $finish; with completion-emission then $finish.
    # Use a targeted multi-line replace anchored on the BB_PACKAGE line + $finish.
    import re
    # The finish following BB_PACKAGE (both PASS and FAIL shapes covered).
    pattern = re.compile(
        r'(BB_PACKAGE verdict=(?:PASS|FAIL)[^\n]*\n)(\s*)\$finish;',
        re.MULTILINE,
    )
    def repl(m):
        bb_line, indent = m.group(1), m.group(2)
        return (
            bb_line
            + indent + '$display("VERILATOR_RUN_COMPLETE");\n'
            + indent + 'if (' + err_var + ' == 0) $display("exit:0");\n'
            + indent + 'else                         $display("exit:1");\n'
            + indent + '$finish;'
        )
    new_text, n = pattern.subn(repl, text)
    if n != 1:
        print(f"WARN {tb_name}: pattern matched {n} times (expected 1); finish injection skipped", file=sys.stderr)
        # Fall back: write the string-replaced text without injection.
        p.write_text(text)
        continue
    p.write_text(new_text)
    print(f"OK {tb_name}: {n} finish-injection; strings updated")

# wp_clk_sva.sv: just update the comment string (no markers there).
p = SRC / "wp_clk_sva.sv"
t = p.read_text().replace("RTL-C-0018", "RTL-C-0021").replace("run-1784602218", "run-1784662084")
p.write_text(t)
print("OK wp_clk_sva.sv: comment strings updated")
