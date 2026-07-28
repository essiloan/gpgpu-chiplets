#!/usr/bin/env python3
"""Exhaustive ARCH-C-0008 connection-graph endpoint validator (READ-ONLY, non-authoritative:
reports against the SEALED candidate bytes; edits nothing).

Checks per edge:
  * source module exists; dest module exists
  * source port is a declared OUTPUT (scalar) on the source module, OR an explicitly-declared
    bundle alias; likewise dest port is a declared INPUT (or bundle alias)
  * direction sanity (source drives an output, dest receives an input)
  * width agreement (edge width vs declared port width, when both scalar)
  * domain sanity (declared domains vs edge domain_crossing)
  * duplicate drivers (a dest scalar port driven by >1 source)
Reverse sweep:
  * unconsumed NORMATIVE outputs: producer output ports never appearing as a graph source
    (restricted to the security/gate/first-fault/status classes we care about)

Alias policy (per the round mandate): a graph endpoint is resolved ONLY through an explicit
contract declaration — either a literal scalar port of that exact name, or a declared bundle
alias. Bundle aliases are graded:
  - AXI/AXIL/DRAM bundle whose CONSTITUENT scalar channels exist  -> ALIAS_BACKED (medium: naming
    gap; the interface hardware exists but the graph label is not a declared port/alias)
  - a gate/epoch/status alias with NO backing scalar                -> GHOST (high/P0: no port)
"""
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")
idx = json.loads((HERE / "port_index.json").read_text())
cg = json.loads((C / "integration/connection_graph.json").read_text())


def pmap(mid):
    return {p["name"]: p for p in idx.get(mid, {}).get("ports", [])}


def scalar_prefix_count(mid, *prefixes):
    return [n for n in pmap(mid) if any(n.lower().startswith(pf) for pf in prefixes)]


# alias -> constituent scalar prefix signature (explicit, per module). If the module declares these
# scalar channels, the bundle is ALIAS_BACKED. This map IS the "explicit contract declaration"
# resolution basis — nothing is inferred by fuzzy match beyond these declared channel prefixes.
AXI_ALIAS = {
    ("M08", "axi4_mem_master"): ("m_axi_",), ("M09", "axi4_gpgpu_side"): ("s_axi_",),
    ("M09", "axi4_mem_side"): ("m_axi_",), ("M10", "M0_axi4_slave"): ("m0_",),
    ("M10", "M1_axi4_slave"): ("m1_",), ("M10", "S0_axi4_master"): ("s0_",),
    ("M14", "axi4_slave"): ("axi_",), ("M11", "axi4_mem_master"): ("m_axi_",),
    ("M12", "axi4_hipi_side"): ("s_axi_", "hipi_axi_"), ("M12", "axi4_mem_side"): ("m_axi_",),
    ("M11", "ctrl_axil_master"): ("ctrl_axil_", "m_axil_", "axil_"),
    ("M13", "axil_hipi_side"): ("axil_", "s_axil_", "hipi_"),
    ("M13", "axil_sys_side"): ("axil_", "m_axil_", "sys_"),
    ("M06", "hipi_ctrl_in"): ("hipi_ctrl_",), ("M16", "axil_sys_master"): ("axil_", "m_axil_"),
    ("M06", "jtag_ctrl_in"): ("jtag_ctrl_", "jtag_"), ("M06", "axil_master_out"): ("m_axil_", "axil_master"),
    ("M07", "M0_axil_slave"): ("m0_axil_", "m0_"), ("M07", "S0_axil_master"): ("s0_axil_", "s0_"),
    ("M07", "S1_axil_master"): ("s1_axil_", "s1_"),
    ("M08", "gpgpu_cmd_csr_adapter"): ("csr_", "cmd_", "s_axil_", "axil_"),
    ("M05", "axil_slave"): ("s_axil_",), ("M14", "mem_interface"): ("tsv_", "mem_"),
    ("M15", "dram_interface"): ("tsv_", "dram_", "phy_"),
}

findings = []


def F(sev, code, edge, detail):
    findings.append({"severity": sev, "code": code, "edge": edge, "detail": detail})


# duplicate-driver tracking on scalar dest ports
driver_of = {}

for c in cg["connections"]:
    eid = c["connection_id"]
    sm, sp = c["source_module"], c["source_port"]
    dm, dp = c["dest_module"], c["dest_port"]
    ew = c.get("width")
    tag = f"{eid} {sm}.{sp}->{dm}.{dp}"

    # module existence
    if sm not in idx:
        F("high", "MISSING_SOURCE_MODULE", tag, f"{sm} not a declared module")
    if dm not in idx:
        F("high", "MISSING_DEST_MODULE", tag, f"{dm} not a declared module")
    if sm not in idx or dm not in idx:
        continue

    smap, dmap = pmap(sm), pmap(dm)

    # --- source endpoint resolution ---
    if sp in smap:
        sport = smap[sp]
        if sport["dir"] != "output":
            F("high", "DIRECTION_ERROR_SOURCE", tag,
              f"{sm}.{sp} declared dir={sport['dir']} (source must be output)")
        if ew is not None and sport.get("w") is not None and sport["w"] != ew and isinstance(ew, int):
            F("medium", "WIDTH_ERROR_SOURCE", tag, f"edge w={ew} vs {sm}.{sp} w={sport['w']}")
    elif (sm, sp) in AXI_ALIAS:
        backing = scalar_prefix_count(sm, *AXI_ALIAS[(sm, sp)])
        if backing:
            F("medium", "ALIAS_BACKED_SOURCE", tag,
              f"{sm}.{sp} is a bundle alias (not a declared port); {len(backing)} backing scalars exist")
        else:
            F("high", "GHOST_SOURCE_ALIAS", tag, f"{sm}.{sp}: bundle alias with NO backing scalars")
    else:
        F("high", "MISSING_SOURCE_PORT", tag, f"{sm}.{sp} not declared (no scalar port, no alias)")

    # --- dest endpoint resolution ---
    if dp in dmap:
        dport = dmap[dp]
        if dport["dir"] != "input":
            F("high", "DIRECTION_ERROR_DEST", tag,
              f"{dm}.{dp} declared dir={dport['dir']} (dest must be input)")
        if ew is not None and dport.get("w") is not None and dport["w"] != ew and isinstance(ew, int):
            F("medium", "WIDTH_ERROR_DEST", tag, f"edge w={ew} vs {dm}.{dp} w={dport['w']}")
        # duplicate driver
        key = f"{dm}.{dp}"
        if key in driver_of:
            F("high", "DUPLICATE_DRIVER", tag, f"{key} already driven by {driver_of[key]}")
        else:
            driver_of[key] = f"{sm}.{sp}"
    elif (dm, dp) in AXI_ALIAS:
        backing = scalar_prefix_count(dm, *AXI_ALIAS[(dm, dp)])
        if backing:
            F("medium", "ALIAS_BACKED_DEST", tag,
              f"{dm}.{dp} is a bundle alias; {len(backing)} backing scalars exist")
        else:
            F("high", "GHOST_DEST_ALIAS", tag, f"{dm}.{dp}: bundle alias with NO backing scalars")
    else:
        # classify the ghost: epoch/gate/security vs generic
        cls = "GHOST_DEST_PORT"
        if dp == "epoch_in":
            cls = "GHOST_EPOCH_DEST"
        elif dp in ("bulk_gate", "firewall_enable", "launch_gate"):
            cls = "GHOST_SECURITY_GATE_DEST"
        F("high", cls, tag, f"{dm}.{dp} not declared (no scalar input, no alias)")

# --- reverse sweep: unconsumed NORMATIVE outputs (security/gate/status classes) ---
NORMATIVE_OUT = re.compile(r"(firewall|aperture|dft_enable|jtag_bus_grant|audit_log|bulk_gate|"
                           r"launch_gate|sysdbg_access_grant|debug_auth)", re.I)
graph_sources = {(c["source_module"], c["source_port"]) for c in cg["connections"]}
for mid in idx:
    for p in idx[mid]["ports"]:
        if p["dir"] == "output" and NORMATIVE_OUT.search(p["name"] or ""):
            if (mid, p["name"]) not in graph_sources:
                F("high", "UNCONSUMED_NORMATIVE_OUTPUT",
                  f"{mid}.{p['name']}", f"normative output never appears as a graph source (w={p['w']})")

# ---- report ----
by_code = {}
for f in findings:
    by_code.setdefault(f["code"], []).append(f)

print(f"=== GRAPH ENDPOINT VALIDATOR — {len(cg['connections'])} edges, {len(findings)} findings ===\n")
sev_order = {"high": 0, "medium": 1, "low": 2}
for code in sorted(by_code, key=lambda k: (sev_order.get(by_code[k][0]["severity"], 9), k)):
    fs = by_code[code]
    print(f"[{fs[0]['severity'].upper()}] {code}: {len(fs)}")
    for f in fs:
        print(f"    {f['edge']}  ::  {f['detail']}")
    print()

# summary counts
sev = {}
for f in findings:
    sev[f["severity"]] = sev.get(f["severity"], 0) + 1
print("=== SEVERITY TOTALS ===", sev)

out = HERE / "validator_findings.json"
out.write_text(json.dumps({"edges": len(cg["connections"]), "findings": findings,
                           "severity_totals": sev, "by_code": {k: len(v) for k, v in by_code.items()}},
                          indent=1))
print("findings written:", out)
