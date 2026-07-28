#!/usr/bin/env python3
"""Read-only: for each aliased graph endpoint, check whether the module contract declares it —
either as a literal port name OR via an explicit bundle/alias declaration. Distinguishes a real
bundle interface from a ghost alias."""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
idx = json.loads((HERE / "port_index.json").read_text())


def port_names(mid):
    return {p["name"] for p in idx.get(mid, {}).get("ports", [])}


def has_bundle_decl(mid, name):
    b = idx.get(mid, {}).get("bundles")
    if not b:
        return False
    return name in json.dumps(b)


# the suspicious aliased endpoints observed in the graph
SUSPECT = [
    ("M08", "axi4_mem_master"), ("M09", "axi4_gpgpu_side"), ("M09", "axi4_mem_side"),
    ("M10", "M0_axi4_slave"), ("M10", "M1_axi4_slave"), ("M10", "S0_axi4_master"),
    ("M14", "axi4_slave"), ("M11", "axi4_mem_master"), ("M12", "axi4_hipi_side"),
    ("M12", "axi4_mem_side"), ("M11", "ctrl_axil_master"), ("M13", "axil_hipi_side"),
    ("M13", "axil_sys_side"), ("M06", "hipi_ctrl_in"), ("M16", "axil_sys_master"),
    ("M06", "jtag_ctrl_in"), ("M06", "axil_master_out"), ("M07", "M0_axil_slave"),
    ("M07", "S0_axil_master"), ("M08", "gpgpu_cmd_csr_adapter"), ("M07", "S1_axil_master"),
    ("M05", "axil_slave"), ("M03", "bulk_gate"), ("M10", "bulk_gate"),
    ("M03", "launch_gate"), ("M08", "launch_gate"), ("M03", "firewall_enable"),
    ("M04", "firewall_enable"), ("M14", "mem_interface"), ("M15", "dram_interface"),
    ("M03", "epoch_in"), ("M04", "epoch_in"), ("M16", "epoch_in"), ("M18", "epoch_in"),
    ("M06", "lifecycle_state"), ("M03", "lifecycle_state"),
]
# add all epoch_in destinations
for mid in ("M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13", "M14"):
    SUSPECT.append((mid, "epoch_in"))

print(f"{'endpoint':28} {'literal-port?':13} {'bundle-decl?':12} verdict")
print("-" * 70)
seen = set()
for mid, name in SUSPECT:
    if (mid, name) in seen:
        continue
    seen.add((mid, name))
    lit = name in port_names(mid)
    bun = has_bundle_decl(mid, name)
    if lit:
        v = "OK (literal port)"
    elif bun:
        v = "OK (bundle decl)"
    else:
        v = "*** GHOST ALIAS (undeclared)"
    print(f"{mid + '.' + name:28} {'YES' if lit else 'no':13} {'YES' if bun else 'no':12} {v}")
