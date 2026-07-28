#!/usr/bin/env python3
"""Read-only: M10 firewall/decode enforcement surface + M04 firewall outputs + M03 gate outputs.
Grounds the SYS-009 enforcement-point re-adjudication (CONN-020/021)."""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")


def ports(path):
    d = json.loads((C / path).read_text())
    out = []
    p = d.get("ports")
    if isinstance(p, list):
        out = [(x.get("name"), x.get("direction"), x.get("width"), x.get("domain"), x.get("protocol"))
               for x in p if isinstance(x, dict)]
    elif isinstance(p, dict):
        for grp, lst in p.items():
            if isinstance(lst, list):
                out += [(f"{grp}.{x.get('name')}", x.get("direction"), x.get("width"),
                         x.get("domain"), x.get("protocol")) for x in lst if isinstance(x, dict)]
    return d, out


print("=== M10 ports touching firewall/decode/gate/security/fatal/deny/aperture ===")
d10, p10 = ports("modules/memory/m10_axi_mem_fabric_2m1s.json")
for n, dr, w, dm, pr in p10:
    if any(t in str(n).lower() for t in ("firewall", "decode", "gate", "secur", "fatal", "deny",
                                         "aperture", "bulk", "region", "window", "policy", "decerr", "slverr")):
        print(f"  {dr:6} {n:28} w={w} {dm} {pr}")
print("  -- M10 error_response / firewall section --")
for k in ("error_response", "firewall", "access_matrix", "decode", "fatal_cause", "security"):
    if k in d10:
        print(f"    {k}: {json.dumps(d10[k])[:240]}")

print("\n=== M04 firewall/security outputs ===")
d04, p04 = ports("modules/mgmt/m04_security_policy_agent.json")
for n, dr, w, dm, pr in p04:
    if dr == "output" and any(t in str(n).lower() for t in ("firewall", "aperture", "deny", "gate", "secur", "bulk", "enable")):
        print(f"  {dr:6} {n:28} w={w} {dm} {pr}")

print("\n=== M03 gate/firewall outputs ===")
d03, p03 = ports("modules/mgmt/m03_local_system_controller.json")
for n, dr, w, dm, pr in p03:
    if dr == "output" and any(t in str(n).lower() for t in ("gate", "firewall", "bulk", "launch", "enable")):
        print(f"  {dr:6} {n:28} w={w} {dm} {pr}")

print("\n=== M08 launch_gate consumer? ===")
d08, p08 = ports("modules/core/m08_gpgpu_subsystem_wrapper.json")
for n, dr, w, dm, pr in p08:
    if any(t in str(n).lower() for t in ("launch", "gate", "doorbell")):
        print(f"  {dr:6} {n:28} w={w} {dm} {pr}")
