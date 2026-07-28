#!/usr/bin/env python
import json, re, glob, os
from collections import Counter
rr = "designs/gpgpu_chiplets/verification/runs/run-1784733702"
wd = sorted(glob.glob(rr + "/WP-SYS-COMPILE-RTL-C-0024_*"), key=os.path.getmtime)[-1]
f = json.load(open(wd + "/job_facts.json"))
print("job_facts keys:", list(f.keys()))
print(json.dumps(f, indent=1)[:1200])
err = open(wd + "/stderr.log", errors="replace").read()
# which files own MULTIDRIVEN + PINMISSING
for kind in ["MULTIDRIVEN", "PINMISSING"]:
    print("\n==", kind, "==")
    for m in re.finditer(r"%Warning-" + kind + r": ([^:]+):(\d+)", err):
        base = os.path.basename(m.group(1))
        print("  ", base, m.group(2))
