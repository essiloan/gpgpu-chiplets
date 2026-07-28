#!/usr/bin/env python
"""Coordinator: mint verif_candidate_id + attach captured lessons to joined_flow,
then the assembler re-run will carry them. The verif_candidate_id is a sha over the
input vector that defines verification meaning (refactor plan §8.3):
{rtl_candidate_id, profile_id, plan_id, capability_probe_id, tb/property/coverage sets}.
"""
import json
import hashlib
from pathlib import Path

RUN = Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784200774")
PLAN_ID = "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918"
JF = RUN / "release" / "joined_flow.json"

j = json.loads(JF.read_text())

# Mint verif_candidate_id = VER-C-<12 hex> over the ordered input vector.
vector = "|".join([
    "RTL-C-0009",
    "system-gpgpu-no-uvm",
    PLAN_ID,
    "cap-16ad36278d5e660c",          # capability probe id
    "run-1784200774",
    "verif_iteration=2",
])
digest = hashlib.sha256(vector.encode()).hexdigest()
verif_cid = "VER-C-" + digest[:12].upper()

j["candidate"] = {"verif_candidate_id": verif_cid, "rtl_candidate_id": "RTL-C-0009"}

# Attach the two captured lessons (paths written by bb-capture-lesson).
j["lessons"] = [
    {
        "path": "wiki/lessons/verification/cdc-short-lived-state-tb-observability-race-extend-stub-hold-tim.md",
        "title": "CDC/short-lived-state TB observability race: extend stub hold-time or bounded-poll, do not blame RTL",
        "kind": "pitfall",
        "stage": "verification",
    },
    {
        "path": "wiki/lessons/verification/jaspergold-on-this-box-proxy-clear-nettype-normalize-and-abstrac.md",
        "title": "JasperGold on this box: proxy-clear, nettype-normalize, and abstract behavioral memory before FPV",
        "kind": "tool-recipe",
        "stage": "verification",
    },
]

JF.write_text(json.dumps(j, indent=1))
print("minted verif_candidate_id:", verif_cid)
print("lessons attached:", len(j["lessons"]))
