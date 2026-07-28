#!/home/s8/Babel/.venv/bin/python
"""One-TB smoke build for WP-CLK: confirm the runner+Verilator+gcc13 path works
before running all 4 TBs. Compiles only tb_clk_rst_mgr (no CBB dep, fastest).
"""
import sys
sys.path.insert(0, "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784662084/packages/WP-CLK/manifest")
import run_build  # noqa
import json

# Just build+sim tb_clk_rst_mgr
tb_def = run_build.TB_DEFS[0]
print(f"=== Smoke build/sim for {tb_def['top']} ===")
crc, obj = run_build.build_one(tb_def)
print(f"compile_rc={crc} obj_dir={obj}")
if crc == 0:
    src_rc, stdout = run_build.run_one(tb_def, obj)
    print(f"sim_rc={src_rc}")
    m = run_build.parse_markers(stdout)
    print("markers:", json.dumps(m, indent=2))
    # tail of stdout
    print("--- stdout tail ---")
    print(stdout[-1500:])
