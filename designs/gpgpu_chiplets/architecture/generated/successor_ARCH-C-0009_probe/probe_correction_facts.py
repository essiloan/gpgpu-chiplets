#!/usr/bin/env python3
"""Read-only: extract the exact port/graph facts needed to author the 9 ARCH-C-0009 corrections."""
import json
from pathlib import Path

C8 = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")


def load(rel):
    return json.loads((C8 / rel).read_text())


def ports(doc):
    out = []
    p = doc.get("ports")
    if isinstance(p, list):
        for x in p:
            if isinstance(x, dict) and x.get("name"):
                out.append((x["name"], x.get("direction"), x.get("width"), x.get("domain")))
    elif isinstance(p, dict):
        for grp, lst in p.items():
            if isinstance(lst, list):
                for x in lst:
                    if isinstance(x, dict) and x.get("name"):
                        out.append((f"{grp}.{x['name']}", x.get("direction"), x.get("width"), x.get("domain")))
    return out


# module file map
MF = {}
for f in (C8 / "modules").rglob("*.json"):
    d = json.loads(f.read_text())
    if d.get("module_id"):
        MF[d["module_id"]] = str(f.relative_to(C8))

print("=== module files ===")
for m in sorted(MF):
    print(f"  {m}: {MF[m]}")

print("\n=== #2 firewall: M04 firewall outputs + M10 domain/reset ports ===")
m04 = load(MF["M04"])
for n, dr, w, dm in ports(m04):
    if dr == "output" and any(t in n.lower() for t in ("firewall", "aperture", "deny")):
        print(f"  M04 {dr} {n} w={w} {dm}")
m10 = load(MF["M10"])
m10doms = {dm for _, _, _, dm in ports(m10)}
print(f"  M10 domains: {m10doms}; M10 reset/clk ports:",
      [n for n, dr, w, dm in ports(m10) if 'rst' in n.lower() or n.lower().startswith('clk')])
print("  M10 fatal/error ports:", [n for n, dr, w, dm in ports(m10) if any(t in n.lower() for t in ('fatal', 'error', 'resp', 'decerr'))][:8])

print("\n=== #3 first-fault: producer output names + M01 legs ===")
for mid in ("M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13", "M14"):
    ff = [(n, dr, w) for n, dr, w, dm in ports(load(MF[mid])) if 'first_fault' in n.lower() and dr == 'output']
    print(f"  {mid}: {ff if ff else 'NO first_fault output'}")
m01 = load(MF["M01"])
print("  M01 ff_leg inputs:", [n for n, dr, w, dm in ports(m01) if 'ff_leg' in n.lower() or 'first_fault' in n.lower()])

print("\n=== #5 epoch: M02 obligation + epoch outputs ===")
m02 = load(MF["M02"])
print("  M02 epoch outputs:", [(n, w) for n, dr, w, dm in ports(m02) if 'epoch' in n.lower() and dr == 'output'])
for vo in m02.get("verification_obligations", []):
    s = vo if isinstance(vo, str) else json.dumps(vo)
    if 'epoch' in s.lower() and ('consumer' in s.lower() or 'exclude' in s.lower() or '14' in s):
        print("  OBLIGATION:", s[:180])

print("\n=== #6 lifecycle: M16/M17/M18/M05 lifecycle+auth inputs ===")
for mid in ("M16", "M17", "M18", "M05"):
    li = [(n, dr, w) for n, dr, w, dm in ports(load(MF[mid])) if ('lifecycle' in n.lower() or 'auth' in n.lower()) and dr == 'input']
    print(f"  {mid}: {li}")
print("  M04 lifecycle/auth/debug outputs:", [(n, w) for n, dr, w, dm in ports(m04) if any(t in n.lower() for t in ('lifecycle', 'auth', 'debug')) and dr == 'output'])
