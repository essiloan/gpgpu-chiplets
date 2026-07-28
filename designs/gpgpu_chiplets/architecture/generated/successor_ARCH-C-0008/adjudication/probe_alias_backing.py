#!/usr/bin/env python3
"""Read-only: grade each ghost alias by whether BACKING scalar ports exist.
 - AXI/AXIL bundle -> does the module declare constituent axi*/axil* channel scalars?
 - epoch_in -> does the module declare ANY epoch-like input scalar (epoch/reset_epoch/current_epoch)?
 - bulk_gate/launch_gate/firewall_enable -> does the consumer declare a matching scalar input?
This separates 'bundle-alias naming gap (scalars exist)' from 'true missing port / ghost edge'."""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
idx = json.loads((HERE / "port_index.json").read_text())


def ports(mid):
    return idx.get(mid, {}).get("ports", [])


def names(mid):
    return [p["name"] for p in ports(mid)]


def inputs(mid):
    return [p["name"] for p in ports(mid) if p["dir"] == "input"]


def count_prefix(mid, *prefixes):
    return [n for n in names(mid) if any(n.lower().startswith(pf) for pf in prefixes)]


print("=== AXI/AXIL bundle aliases: do constituent scalar channels exist? ===")
AXI_ENDPOINTS = [
    ("M08", "axi4_mem_master", ("axi", "m_axi", "mem_axi")),
    ("M09", "axi4_gpgpu_side", ("axi", "gpgpu_axi", "s_axi")),
    ("M09", "axi4_mem_side", ("axi", "mem_axi", "m_axi")),
    ("M10", "M0_axi4_slave", ("m0_", "s0_", "axi")),
    ("M10", "S0_axi4_master", ("s0_", "m_", "axi")),
    ("M14", "axi4_slave", ("axi", "s_axi")),
    ("M07", "S0_axil_master", ("s0_", "axil", "m_axil")),
    ("M05", "axil_slave", ("axil", "s_axil", "axi")),
    ("M06", "hipi_ctrl_in", ("hipi", "axil", "s_")),
]
for mid, alias, prefixes in AXI_ENDPOINTS:
    backing = count_prefix(mid, *prefixes)
    print(f"  {mid}.{alias}: constituent scalars matching {prefixes} -> {len(backing)} "
          f"(e.g. {backing[:4]})")

print("\n=== epoch_in destinations: any epoch-like INPUT scalar declared? ===")
EPOCH_DESTS = ["M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13",
               "M14", "M16", "M18"]
for mid in EPOCH_DESTS:
    ep = [n for n in inputs(mid) if "epoch" in n.lower()]
    print(f"  {mid}: epoch-like inputs -> {ep if ep else 'NONE'}")

print("\n=== gate consumers: matching scalar INPUT? ===")
for mid, sig in [("M10", "bulk_gate"), ("M08", "launch_gate"), ("M04", "firewall_enable")]:
    hit = [n for n in inputs(mid) if sig in n.lower()]
    near = [n for n in inputs(mid) if any(t in n.lower() for t in sig.split("_"))]
    print(f"  {mid}.{sig}: exact input={hit if hit else 'NONE'}  near={near[:5]}")

print("\n=== DRAM-native bundle: M14.mem_interface / M15.dram_interface backing ===")
for mid, alias in [("M14", "mem_interface"), ("M15", "dram_interface")]:
    tsv = [n for n in names(mid) if any(t in n.lower() for t in ("tsv", "mem", "dram", "phy"))]
    print(f"  {mid}.{alias}: tsv/mem/dram scalars -> {len(tsv)} (e.g. {tsv[:5]})")
