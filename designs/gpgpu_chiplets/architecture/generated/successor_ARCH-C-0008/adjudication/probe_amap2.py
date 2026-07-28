#!/usr/bin/env python3
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")

am = json.loads((C / "system/address_map_contract.json").read_text())
content = am.get("content", {})
print("=== address content keys ===", list(content.keys()) if isinstance(content, dict) else type(content))
if isinstance(content, dict):
    for k, v in content.items():
        if isinstance(v, list) and v and isinstance(v[0], dict):
            print(f"\n-- {k} ({len(v)}) --")
            for r in v[:12]:
                print("  ", {kk: r.get(kk) for kk in ("name", "base", "base_addr", "size", "access", "perm", "region", "aperture", "target") if kk in r})

print("\n=== M08 wrapper_ctrl_fsm full transitions ===")
m08 = json.loads((C / "modules/core/m08_gpgpu_subsystem_wrapper.json").read_text())
fsm = m08.get("fsm")
for t in fsm.get("transitions", []):
    print("  ", t.get("from"), "->", t.get("to"), "::", t.get("trigger"))
