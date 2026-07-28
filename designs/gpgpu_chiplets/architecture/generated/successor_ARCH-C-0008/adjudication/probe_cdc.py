#!/usr/bin/env python3
"""Read-only: verify the CDC crossings + existing completion-status paths that anchor the M03
producer-ack verdicts. Independent check against sealed ARCH-C-0008 bytes."""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")

cdc = json.loads((C / "integration/cdc_inventory.json").read_text())
crossings = cdc.get("crossings") or cdc.get("cdc_crossings") or []
print(f"=== CDC inventory: {len(crossings)} crossings ===")
for x in crossings:
    frm = x.get("from_domain") or x.get("src_domain") or x.get("from")
    to = x.get("to_domain") or x.get("dst_domain") or x.get("to")
    prim = x.get("primitive") or x.get("sync")
    w = x.get("width")
    served = x.get("connections_served") or x.get("connection_ids")
    payload = x.get("payload") or x.get("signal") or x.get("note", "")
    # show crossings relevant to the 3 producers
    blob = json.dumps(x).lower()
    if any(t in blob for t in ("init", "link", "retrain", "epoch", "gpu", "clk_mem", "clk_hipi",
                               "clk_gpgpu", "drain")):
        print(f"  {x.get('id') or x.get('cdc_id')}: {frm}->{to} prim={prim} w={w} served={served}")
        if payload:
            print(f"      payload: {str(payload)[:120]}")

# the existing dram_init_valid completion path
print("\n=== connection edges into M03 (existing completion-status paths) ===")
cg = json.loads((C / "integration/connection_graph.json").read_text())
for c in cg["connections"]:
    if c["dest_module"] == "M03":
        print("  ", c["connection_id"], c["source_module"], c["source_port"], "->",
              c["dest_port"], f"({c.get('protocol')}, w={c.get('width')}, "
              f"cross={c.get('domain_crossing')})")
