#!/home/s8/Babel/.venv/bin/python
"""lint_abs.py — license-free slang elaboration check of the abstraction/miter/mutant SV.
Routes slang through a Python subprocess (verification-owned quick check, not an EDA proof).
"""
import subprocess, sys, shutil, os

slang = shutil.which("slang") or "/home/s8/.local/bin/slang"
B = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/formal/P-DRAM"

SUITES = {
    "abstract_top": [
        f"{B}/normalized/dram_stack_controller.sv",
        f"{B}/abstraction/dram_stack_blackbox_abs.sv",
        f"{B}/abstraction/wp_dram_fpv_abs_top.sv",
    ],
    "miter": [
        f"{B}/normalized/dram_stack_blackbox.sv",
        f"{B}/abstraction/dram_stack_blackbox_abs.sv",
        f"{B}/miter/dram_control_projection_miter.sv",
    ],
    "mutA": [
        f"{B}/normalized/dram_stack_controller.sv",
        f"{B}/mutation_abs/dram_stack_blackbox_abs_mutA.sv",
        f"{B}/mutation_abs/wp_dram_fpv_mutA_top.sv",
    ],
    "mutB": [
        f"{B}/mutation_abs/dram_stack_controller_mutB.sv",
        f"{B}/abstraction/dram_stack_blackbox_abs.sv",
        f"{B}/mutation_abs/wp_dram_fpv_mutB_top.sv",
    ],
}

rc_all = 0
for name, files in SUITES.items():
    cmd = [slang, "--lint-only", "--timescale=1ns/1ps",
           "-Wno-unused-def", "-Wno-unused-port", *files]
    p = subprocess.run(cmd, capture_output=True, text=True)
    # slang returns non-zero on errors; warnings are fine
    errs = [l for l in (p.stdout + p.stderr).splitlines() if "error:" in l.lower()]
    status = "OK" if p.returncode == 0 and not errs else "FAIL"
    print(f"=== {name}: {status} (rc={p.returncode}, {len(errs)} errors) ===")
    if errs:
        rc_all = 1
        for l in errs[:20]:
            print("   ", l)
    # show first few warnings for visibility
    warns = [l for l in (p.stdout + p.stderr).splitlines() if "warning:" in l.lower()]
    for l in warns[:4]:
        print("    [warn]", l)

sys.exit(rc_all)
