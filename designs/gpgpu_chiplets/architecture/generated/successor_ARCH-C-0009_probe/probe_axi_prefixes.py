#!/usr/bin/env python3
"""Read-only: dump the actual scalar port-name prefixes for each AXI/AXIL bundle module so the
exact-member alias maps are correct (not guessed)."""
import json
from pathlib import Path
from collections import Counter

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/generated/successor_ARCH-C-0009/contract")
MF = {}
for f in (C / "modules").rglob("*.json"):
    d = json.loads(f.read_text())
    if d.get("module_id"):
        MF[d["module_id"]] = f


def names(mid):
    d = json.loads(MF[mid].read_text())
    p = d.get("ports")
    out = []
    if isinstance(p, list):
        out = [x["name"] for x in p if isinstance(x, dict) and x.get("name")]
    elif isinstance(p, dict):
        for g in p.values():
            if isinstance(g, list):
                out += [x["name"] for x in g if isinstance(x, dict) and x.get("name")]
    return out


for mid in ("M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13", "M14", "M15", "M16"):
    ns = names(mid)
    # first token prefix histogram
    pref = Counter(n.split("_")[0] + "_" for n in ns)
    print(f"\n{mid} ({len(ns)} ports) prefixes: {dict(pref.most_common(8))}")
    # show axi/axil-ish
    axi = [n for n in ns if 'axi' in n.lower()][:6]
    if axi:
        print(f"   axi sample: {axi}")
