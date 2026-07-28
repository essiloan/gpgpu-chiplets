#!/usr/bin/env python3
"""Run the hardened AC-G8 endpoint check against the STAGED (pre-seal) ARCH-C-0009 contract, by
reusing architecture_endpoint_check's pure logic against the staged dir. Iterate before sealing."""
import json
import sys
from pathlib import Path

sys.path.insert(0, "/home/s8/Babel/.claude/scripts")
import architecture_endpoint_check as ep  # noqa: E402

STAGE = Path(__file__).resolve().parent
CONTRACT = STAGE / "contract"


def load_staged():
    cg = json.loads((CONTRACT / "integration/connection_graph.json").read_text())
    index, aliases = {}, {}
    for f in sorted((CONTRACT / "modules").rglob("*.json")):
        doc = json.loads(f.read_text())
        mid = doc.get("module_id")
        if not mid:
            continue
        index.setdefault(mid, {"ports": []})["ports"].extend(ep._extract_ports(doc))
        for alias, members in ep._declared_aliases(doc, mid).items():
            aliases[(mid, alias)] = members
    return cg, index, aliases


# monkeypatch check_endpoints internals by calling the pure pieces
cg, index, aliases = load_staged()

# reproduce the per-edge + reverse-sweep logic by temporarily driving check_endpoints via a fake
# candidate loader: easiest is to replicate the findings loop using the module's helpers.
import re  # noqa: E402
findings = []


def add(sev, code, obj, detail):
    findings.append({"severity": sev, "invariant": code, "object_id": obj, "detail": detail})


def pmap(mid):
    return {p["name"]: p for p in index.get(mid, {}).get("ports", [])}


driver_of = {}
for c in cg["connections"]:
    sm, sp, dm, dp = c.get("source_module"), c.get("source_port"), c.get("dest_module"), c.get("dest_port")
    ew, xing = c.get("width"), c.get("domain_crossing")
    tag = f"{c['connection_id']} {sm}.{sp}->{dm}.{dp}"
    if sm not in index:
        add("critical", "MISSING_MODULE", tag, sm); continue
    if dm not in index:
        add("critical", "MISSING_MODULE", tag, dm); continue
    smap, dmap = pmap(sm), pmap(dm)
    if sp in smap:
        if smap[sp]["dir"] != "output":
            if not (sm == "M01" and smap[sp]["dir"] == "input"):
                add("high", "DIRECTION_MISMATCH", tag, f"src dir={smap[sp]['dir']}")
            else:
                add("medium", "TOP_BOUNDARY_DIRECTION", tag, "top-in as source")
        if isinstance(ew, int) and isinstance(smap[sp].get("w"), int) and smap[sp]["w"] != ew:
            add("high", "WIDTH_MISMATCH", tag, f"{ew} vs {smap[sp]['w']}")
    else:
        ok, why = ep._alias_ok(index, aliases, sm, sp, "output")
        if not ok:
            code = "UNDECLARED_ALIAS" if aliases.get((sm, sp)) is not None or ep._looks_bundle(sp) else "MISSING_PORT"
            add("high", code, tag, why)
    if dp in dmap:
        if dmap[dp]["dir"] != "input":
            if not (dm == "M01" and dmap[dp]["dir"] == "output"):
                add("high", "DIRECTION_MISMATCH", tag, f"dst dir={dmap[dp]['dir']}")
            else:
                add("medium", "TOP_BOUNDARY_DIRECTION", tag, "top-out as dest")
        if isinstance(ew, int) and isinstance(dmap[dp].get("w"), int) and dmap[dp]["w"] != ew:
            add("high", "WIDTH_MISMATCH", tag, f"{ew} vs {dmap[dp]['w']}")
        sdom, ddom = smap.get(sp, {}).get("dom"), dmap[dp].get("dom")
        if sdom and ddom and sdom != ddom and not xing:
            add("high", "DOMAIN_MISMATCH", tag, f"{sdom}!={ddom} no crossing")
        key = f"{dm}.{dp}"
        arb = bool(c.get("arbitrated")) or c.get("protocol") == "first-fault"
        if key in driver_of and not arb:
            add("high", "DUPLICATE_DRIVER", tag, f"already {driver_of[key]}")
        elif key not in driver_of:
            driver_of[key] = f"{sm}.{sp}"
    else:
        ok, why = ep._alias_ok(index, aliases, dm, dp, "input")
        if not ok:
            code = "UNDECLARED_ALIAS" if aliases.get((dm, dp)) is not None or ep._looks_bundle(dp) else "MISSING_PORT"
            if code == "MISSING_PORT" and ep.REQUIRED_SECURITY_IN_RX.search(dp or ""):
                add("critical", "MISSING_PORT", tag, why)
            else:
                add("high", code, tag, why)

gs = {(c.get("source_module"), c.get("source_port")) for c in cg["connections"]}
gd = {(c.get("dest_module"), c.get("dest_port")) for c in cg["connections"]}
for mid in index:
    for p in index[mid]["ports"]:
        if p.get("deprecated"):
            continue
        if p["dir"] == "output" and ep.NORMATIVE_OUT_RX.search(p["name"] or "") and (mid, p["name"]) not in gs:
            sev = "critical" if re.search(r"firewall|aperture", p["name"], re.I) else "high"
            add(sev, "UNCONSUMED_NORMATIVE_OUTPUT", f"{mid}.{p['name']}", "no graph source")
        if p.get("test_injection"):
            continue
        if p["dir"] == "input" and ep.REQUIRED_SECURITY_IN_RX.search(p["name"] or "") and (mid, p["name"]) not in gd:
            add("high", "UNDRIVEN_REQUIRED_SECURITY_INPUT", f"{mid}.{p['name']}", "no driver")

by = {}
for f in findings:
    by.setdefault(f["invariant"], []).append(f["object_id"])
crit = sum(1 for f in findings if f["severity"] == "critical")
high = sum(1 for f in findings if f["severity"] == "high")
med = sum(1 for f in findings if f["severity"] == "medium")
print(f"=== STAGED gate: {len(cg['connections'])} edges, {crit}C/{high}H/{med}M ===")
for code in sorted(by):
    print(f"\n[{code}] {len(by[code])}")
    for o in by[code][:20]:
        print("   ", o)
