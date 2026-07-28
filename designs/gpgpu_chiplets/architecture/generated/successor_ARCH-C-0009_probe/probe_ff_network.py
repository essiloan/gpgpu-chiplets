#!/usr/bin/env python3
"""Read-only: the MAS first_fault_network authority (14 producers / 7 legs) + M01 aggregator."""
import json
from pathlib import Path

D = Path("/home/s8/Babel/designs/gpgpu_chiplets")
mas = json.loads((D / "mas/mas.json").read_text())
ffn = mas.get("first_fault_network")
print("=== MAS first_fault_network keys ===", list(ffn.keys()) if isinstance(ffn, dict) else type(ffn))
if isinstance(ffn, dict):
    for k, v in ffn.items():
        if isinstance(v, list):
            print(f"\n-- {k}: {len(v)} --")
            for it in v[:16]:
                print("   ", json.dumps(it)[:160] if not isinstance(it, str) else it)
        else:
            print(f"  {k}: {json.dumps(v)[:200]}")

# also the candidate connection_graph ff edges producer->leg map
cg = json.loads((D / "architecture/candidates/ARCH-C-0008/contract/integration/connection_graph.json").read_text())
legmap = {}
for c in cg["connections"]:
    if c.get("protocol") == "first-fault":
        legmap.setdefault(c["dest_port"], []).append(c["source_module"])
print("\n=== graph producer->leg map ===")
for leg in sorted(legmap):
    print(f"  {leg}: {legmap[leg]}")
print("total ff producers (edges):", sum(len(v) for v in legmap.values()), "legs:", len(legmap))
