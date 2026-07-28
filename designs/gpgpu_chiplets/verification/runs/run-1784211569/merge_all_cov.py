#!/home/s8/Babel/.venv/bin/python
"""merge_all_cov.py — merge all present WP coverage.dat and report the system aggregate.
Uses verilator_coverage via subprocess (Python, not bash EDA-binary invocation)."""
import subprocess, pathlib, shutil, re

RUN = pathlib.Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569")
VC = "/home/s8/.local/bin/verilator_coverage"

# one merged .dat per WP (prefer the top-level sim_work/coverage.dat)
dats = []
for wp in ["WP-CLK", "WP-CTRL", "WP-COMPUTE", "WP-DRAM", "WP-LINK", "WP-SYS"]:
    cand = list((RUN / "work" / wp).rglob("coverage.dat"))
    # prefer a merged sim_work/coverage.dat, else the first
    top = [c for c in cand if c.parent.name == "sim_work"]
    pick = top[0] if top else (cand[0] if cand else None)
    if pick:
        dats.append(str(pick)); print(f"{wp}: {pick} ({pick.stat().st_size} bytes)")
    else:
        print(f"{wp}: NO coverage.dat")

merged = RUN / "coverage" / "system_merged.dat"
merged.parent.mkdir(exist_ok=True)
subprocess.run([VC, "--write", str(merged), *dats], capture_output=True, text=True, timeout=120)
r = subprocess.run([VC, str(merged)], capture_output=True, text=True, timeout=120)
print("\n=== SYSTEM AGGREGATE ===")
print(r.stdout + r.stderr)
