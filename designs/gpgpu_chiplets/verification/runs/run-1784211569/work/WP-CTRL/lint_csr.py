#!/home/s8/Babel/.venv/bin/python
import subprocess, shutil
slang = shutil.which("slang") or "/home/s8/.local/bin/slang"
RTL = "/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0009/src/designs/gpgpu_chiplets/rtl/ctrl/system_csr.sv"
TB = "/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569/work/WP-CTRL/src/tb_system_csr.sv"
p = subprocess.run([slang, "--lint-only", "--timescale=1ns/1ps",
                    "-Wno-unused-def", "-Wno-unused-port", RTL, TB],
                   capture_output=True, text=True)
errs = [l for l in (p.stdout+p.stderr).splitlines() if "error:" in l.lower()]
print("rc", p.returncode, "errors", len(errs))
for l in errs[:20]: print("  ", l)
