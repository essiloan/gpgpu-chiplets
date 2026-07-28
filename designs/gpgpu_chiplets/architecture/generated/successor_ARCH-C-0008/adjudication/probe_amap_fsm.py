#!/usr/bin/env python3
"""Read-only: address map structure (firewall aperture basis) + M14 init/refresh failure state +
M08 wrapper reset-recovery FSM (scoped-reset completion basis)."""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")

am = json.loads((C / "system/address_map_contract.json").read_text())
print("=== addr map top keys ===", list(am.keys()))
for k, v in am.items():
    if isinstance(v, list) and v and isinstance(v[0], dict):
        print(f"\n-- {k} ({len(v)} entries) --")
        for r in v[:12]:
            print("  ", {kk: r.get(kk) for kk in ("name", "base", "base_addr", "size", "access", "perm", "target", "region") if kk in r})

print("\n=== M14 refresh/init failure model ===")
m14 = json.loads((C / "modules/memory/m14_dram_stack_controller.json").read_text())
for k in ("refresh", "timing_model", "error_completion", "error_response"):
    if k in m14:
        print(f"  {k}: {json.dumps(m14[k])[:280]}")
for c in m14.get("counters", []):
    if isinstance(c, dict) and any(t in str(c.get("name", "")).lower() for t in ("refresh", "init", "overdue")):
        print("  counter:", json.dumps(c)[:200])

print("\n=== M08 wrapper_ctrl_fsm (reset recovery) ===")
m08 = json.loads((C / "modules/core/m08_gpgpu_subsystem_wrapper.json").read_text())
fsm = m08.get("fsm") or m08.get("wrapper_ctrl_fsm")
if fsm:
    print("  ", json.dumps(fsm)[:700])
else:
    for k in m08:
        if "fsm" in k.lower():
            print(f"  {k}:", json.dumps(m08[k])[:700])
