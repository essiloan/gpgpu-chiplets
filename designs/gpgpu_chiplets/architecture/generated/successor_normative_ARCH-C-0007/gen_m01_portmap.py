#!/usr/bin/env python3
"""Regenerate the normative M01 port/connection map from the REVISED staged contracts
(ARCH-C-0007 successor). 17 ports (incl lifecycle_strap) + all M01-touching connections
(incl CONN-069 strap edge). Emitted as candidate-scoped evidence."""
import json, hashlib
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/generated/successor_normative_ARCH-C-0007/contract")
OUT = C.parent / "normative_m01_port_map.json"

m01 = json.loads((C / "modules/mgmt/m01_gpgpu_chiplet_top.json").read_text())
cg = json.loads((C / "integration/connection_graph.json").read_text())

ports = []
for p in m01["ports"]:
    if not isinstance(p, dict):
        continue
    disp = "connected"
    if p["name"] == "lifecycle_strap":
        disp = "connected (M01-004 REVISE: POR-latched; CONN-069 -> M04)"
    elif p["name"] in ("hipi_tx_data", "hipi_rx_data"):
        disp = "blocked (M11 partial fail-closed, PHY evidence-pending)"
    elif p["name"] == "io_host_req_bits":
        disp = "REVISE-open (RTLDEF-M01-002 downstream RTL_FIX: envelope freeze/consumer)"
    elif p["name"] == "io_host_rsp":
        disp = "REVISE-open (RTLDEF-M01-012 downstream RTL_FIX: valid/tag/completion)"
    else:
        disp = "connected"
    ports.append({"name": p["name"], "dir": p.get("direction"), "width": p.get("width"),
                  "domain": p.get("domain"), "protocol": p.get("protocol"), "disposition": disp})

m01_conns = [c for c in cg["connections"]
             if c.get("dest_module") == "M01" or c.get("source_module") == "M01"]

ff = [c for c in m01_conns if c.get("protocol") == "first-fault"]
producers = sorted({c["source_module"] for c in ff})
legs = sorted({c["dest_port"] for c in ff})

doc = {
    "schema_note": "Normative M01 port/connection map — REGENERATED for the ARCH-C-0007 normative "
                   "successor (candidate-scoped evidence). Supersedes the Phase-1 16-port map.",
    "candidate": "ARCH-C-0007 (staged; pre-seal)",
    "source_contracts": "architecture/generated/successor_normative_ARCH-C-0007/contract/",
    "m01_port_count": len(ports),
    "delta_vs_phase1": "17 ports (was 16): +lifecycle_strap[1:0] (M01-004). "
                       "+CONN-069 strap edge, +CONN-070 sysdbg->M06 (M04-005A).",
    "ports": ports,
    "m01_touching_connections": [
        {"id": c["connection_id"], "src": f"{c['source_module']}.{c['source_port']}",
         "dst": f"{c['dest_module']}.{c['dest_port']}", "proto": c.get("protocol"),
         "width": c.get("width"), "crossing": c.get("domain_crossing")}
        for c in m01_conns],
    "first_fault_fanin": {"edges": len(ff), "producers": producers, "legs": legs,
                          "note": "12 ff edges over 7 legs preserved (unchanged by this successor)."},
    "new_normative_edges": [c["connection_id"] for c in cg["connections"]
                            if c["connection_id"] in ("CONN-069", "CONN-070")],
}
OUT.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
sha = hashlib.sha256(OUT.read_bytes()).hexdigest()
print(f"M01 port map regenerated: {len(ports)} ports, {len(m01_conns)} M01-touching connections")
print(f"  first-fault: {len(ff)} edges / {len(legs)} legs / {len(producers)} producers")
print("  new normative edges: CONN-069 (strap->M04), CONN-070 (sysdbg->M06)")
print(f"  sha256={sha}")
