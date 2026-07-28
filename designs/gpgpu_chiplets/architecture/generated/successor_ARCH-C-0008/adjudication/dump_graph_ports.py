#!/usr/bin/env python3
"""Read-only: dump the full ARCH-C-0008 connection graph + a complete port surface for all 18
module contracts (flat-list AND grouped-dict shapes). Feeds the exhaustive endpoint validator."""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0008/contract")
MOD = C / "modules"


def module_files():
    return sorted(MOD.rglob("*.json"))


def extract_ports(doc):
    """Return list of {name,direction,width,domain,protocol,group}. Handles list + grouped-dict."""
    out = []
    p = doc.get("ports")
    if isinstance(p, list):
        for x in p:
            if isinstance(x, dict) and x.get("name"):
                out.append({"name": x["name"], "dir": x.get("direction"), "w": x.get("width"),
                            "dom": x.get("domain"), "proto": x.get("protocol"), "group": None})
    elif isinstance(p, dict):
        for grp, lst in p.items():
            if isinstance(lst, list):
                for x in lst:
                    if isinstance(x, dict) and x.get("name"):
                        out.append({"name": x["name"], "dir": x.get("direction"), "w": x.get("width"),
                                    "dom": x.get("domain"), "proto": x.get("protocol"), "group": grp})
    return out


# build the port index keyed by module_id
index = {}
for f in module_files():
    doc = json.loads(f.read_text())
    mid = doc.get("module_id")
    if not mid:
        continue
    index.setdefault(mid, {"file": str(f.relative_to(C)), "ports": [], "bundles": doc.get("bundles")
                           or doc.get("interface_bundles") or doc.get("logical_bundles")})
    index[mid]["ports"].extend(extract_ports(doc))

print("=== MODULE PORT SURFACE (18 modules) ===")
for mid in sorted(index):
    ports = index[mid]["ports"]
    ins = [p for p in ports if p["dir"] == "input"]
    outs = [p for p in ports if p["dir"] == "output"]
    other = [p for p in ports if p["dir"] not in ("input", "output")]
    grouped = any(p["group"] for p in ports)
    print(f"  {mid}: {len(ports)} ports ({len(ins)} in / {len(outs)} out / {len(other)} other)"
          f"{' [grouped-dict]' if grouped else ''}  bundles={'Y' if index[mid]['bundles'] else 'N'}")

# save the index for the validator
outp = Path(__file__).resolve().parent / "port_index.json"
outp.write_text(json.dumps(index, indent=1))
print(f"\nport index written: {outp}  (modules: {len(index)})")

# dump the full connection graph
cg = json.loads((C / "integration/connection_graph.json").read_text())
conns = cg["connections"]
print(f"\n=== CONNECTION GRAPH: {len(conns)} edges (total_connections field={cg.get('total_connections')}) ===")
for c in conns:
    print(f"  {c['connection_id']}: {c['source_module']}.{c['source_port']} -> "
          f"{c['dest_module']}.{c['dest_port']}  [{c.get('protocol')} w={c.get('width')} "
          f"x={c.get('domain_crossing')}]")
