#!/usr/bin/env python3
"""Read-only: verify consumer input ports + M04-sourced connection edges against the sealed
ARCH-C-0008 candidate bytes. Independent verification of the subagents' claims."""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")


def all_input_names(path):
    d = json.loads((C / path).read_text())
    p = d.get("ports")
    names = []
    if isinstance(p, list):
        names = [x.get("name") for x in p if isinstance(x, dict) and x.get("direction") == "input"]
    elif isinstance(p, dict):
        for grp, lst in p.items():
            if isinstance(lst, list):
                names += [f"{grp}.{x.get('name')}" for x in lst
                          if isinstance(x, dict) and x.get("direction") == "input"]
    return names


SIGS = ("firewall", "aperture", "dft_enable", "audit", "jtag_bus_grant", "bus_grant",
        "sysdbg", "lifecycle")
for mid, path in [("M10", "modules/memory/m10_axi_mem_fabric_2m1s.json"),
                  ("M16", "modules/dft/M16_jtag_tap_debug_gateway.json"),
                  ("M17", "modules/dft/M17_dft_scan_mbist_controller.json"),
                  ("M05", "modules/mgmt/m05_system_csr.json"),
                  ("M06", "modules/mgmt/m06_ctrl_ingress_mux.json")]:
    ins = all_input_names(path)
    print(f"\n=== {mid}: {len(ins)} input ports ===")
    for sig in SIGS:
        hits = [n for n in ins if sig in str(n).lower()]
        if hits:
            print(f"   [{sig}] -> {hits}")

print("\n=== connection_graph edges sourced by M04 ===")
cg = json.loads((C / "integration/connection_graph.json").read_text())
for c in cg["connections"]:
    if c["source_module"] == "M04":
        print("  ", c["connection_id"], c["source_port"], "->", c["dest_module"], c["dest_port"])

# port-list-vs-graph caveat: are there dest_ports referenced in the graph that aren't declared?
print("\n=== caveat check: M10/M16 dest_ports in graph vs declared input ports ===")
for mid in ("M10", "M16"):
    declared = set(n.split(".")[-1] for n in all_input_names(
        {"M10": "modules/memory/m10_axi_mem_fabric_2m1s.json",
         "M16": "modules/dft/M16_jtag_tap_debug_gateway.json"}[mid]))
    graph_dests = {c["dest_port"] for c in cg["connections"] if c["dest_module"] == mid}
    undeclared = sorted(graph_dests - declared)
    print(f"  {mid}: graph dest_ports not in declared input list -> {undeclared}")
