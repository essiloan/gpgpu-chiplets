#!/usr/bin/env python3
"""Read-only: (a) does M03 declare the status inputs the graph wires (dram_init_valid,
hipi_link_state, gpgpu_wrapper_ready ...)?  (b) M04 firewall/audit/dft/jtag binding notes +
verification obligations  (c) address_map apertures for firewall indexing."""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")

m03 = json.loads((C / "modules/mgmt/m03_local_system_controller.json").read_text())
m03_ins = [p["name"] for p in m03["ports"] if isinstance(p, dict) and p.get("direction") == "input"]
print("=== M03 declared status/completion inputs ===")
for n in m03_ins:
    if any(t in n.lower() for t in ("dram_init", "hipi", "link", "u0", "wrapper", "wg_done",
                                    "ready", "gpgpu", "fault", "epoch", "valid")):
        print("  ", n)

print("\n=== M04 binding notes / verification obligations for the 4 signals ===")
m04 = json.loads((C / "modules/mgmt/m04_security_policy_agent.json").read_text())
for p in m04.get("ports", []):
    if isinstance(p, dict) and p.get("name") in (
            "firewall_aperture_enable", "firewall_default_deny", "dft_enable",
            "audit_log_valid", "audit_log_data", "jtag_bus_grant", "sysdbg_access_grant",
            "debug_auth_ok"):
        print(f"  {p['name']} (w={p.get('width')}): {p.get('note','')[:180]}")
print("  -- verification_obligations --")
for v in m04.get("verification_obligations", []):
    s = v if isinstance(v, str) else json.dumps(v)
    if any(t in s.lower() for t in ("firewall", "aperture", "dft", "audit", "jtag", "lock",
                                    "fail-closed", "fail closed", "default")):
        print("   *", s[:200])
print("  -- transactions --")
for t in m04.get("transactions", []):
    s = t if isinstance(t, str) else json.dumps(t)
    if any(k in s.lower() for k in ("audit", "firewall", "dft", "jtag")):
        print("   *", s[:220])

print("\n=== address_map apertures (firewall indexing basis) ===")
am = json.loads((C / "system/address_map_contract.json").read_text())
regions = am.get("regions") or am.get("apertures") or am.get("map") or []
if isinstance(regions, list):
    for r in regions:
        if isinstance(r, dict):
            print("  ", r.get("name"), r.get("base"), r.get("size"), r.get("access") or r.get("perm"))
else:
    print("  regions key shape:", list(am.keys())[:12])
