#!/usr/bin/env python3
"""Run the hardened AC-G8 gate on ARCH-C-0008 and group findings by code -> exact fix list."""
import json
import sys
from pathlib import Path

sys.path.insert(0, "/home/s8/Babel/.claude/scripts")
import architecture_endpoint_check as ep  # noqa: E402

res = ep.check_endpoints("/home/s8/Babel", "gpgpu_chiplets", "ARCH-C-0008")
by = {}
for f in res["findings"]:
    by.setdefault(f["invariant"], []).append(f["object_id"])
for code in sorted(by):
    print(f"\n=== {code}: {len(by[code])} ===")
    for o in by[code]:
        print("  ", o)
