#!/usr/bin/env python
"""Create nettype-normalized copies of the two frozen DRAM RTL files for JasperGold.

JasperGold 2026.03 (-sv09/-sv12) rejects `input logic`/`output logic` ports under
`default_nettype none` with VERI-1906, even though the files are legal SV2012 and
compile+elaborate cleanly under Verilator (WP-DRAM built Vdram_subsystem_wrap rc=0)
and slang. The RTL is FROZEN/read-only, so we cannot edit it in place.

Transform: neutralize ONLY the single opening `default_nettype none` directive line
(-> `default_nettype wire`). This changes only implicit-net inference; since both
files elaborate cleanly under Verilator with zero implicit nets, functional behavior
is byte-for-byte identical in logic. We emit a unified diff proving exactly one line
differs per file. This is a verification-owned TOOL-PORTABILITY transform, documented
and attested — it does NOT modify the released RTL and does NOT change any logic line.
"""
import difflib
import hashlib
from pathlib import Path

ROOT = Path("/home/s8/Babel")
OUT = ROOT / "designs/gpgpu_chiplets/verification/runs/run-1784200774/formal/P-DRAM/normalized"
OUT.mkdir(parents=True, exist_ok=True)

FILES = [
    ("dram_stack_blackbox.sv", ROOT / "designs/gpgpu_chiplets/rtl/dram/dram_stack_blackbox.sv"),
    ("dram_stack_controller.sv", ROOT / "designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv"),
]

diffs = []
for name, src in FILES:
    orig = src.read_text().splitlines(keepends=True)
    norm = []
    changed = 0
    for i, line in enumerate(orig):
        # Only neutralize the FIRST opening 'default_nettype none' (the module-guard one).
        if changed == 0 and line.strip() == "`default_nettype none":
            norm.append(line.replace("`default_nettype none", "`default_nettype wire"))
            changed += 1
        else:
            norm.append(line)
    dst = OUT / name
    dst.write_text("".join(norm))
    diff = list(difflib.unified_diff(orig, norm, fromfile=f"frozen/{name}", tofile=f"normalized/{name}"))
    diffs.extend(diff)
    changed_lines = sum(1 for d in diff if (d.startswith("+") or d.startswith("-")) and not d.startswith(("+++", "---")))
    print(f"{name}: normalized copy written, {changed_lines} changed diff-lines (expect 2 = 1 removed + 1 added)")
    print(f"  orig sha256: {hashlib.sha256(src.read_bytes()).hexdigest()}")
    print(f"  norm sha256: {hashlib.sha256(dst.read_bytes()).hexdigest()}")

(OUT / "normalize.diff").write_text("".join(diffs))
print("diff written:", OUT / "normalize.diff")
