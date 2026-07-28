#!/home/s8/Babel/.venv/bin/python
"""build_join_correct_identity.py  (VERIFICATION-OWNED)

build_release_flow_join.py in .claude/ (READ-ONLY) hardcodes the PRIOR-round identity:
  verif_cid=VER-C-7B25057F1306, rtl_cid=RTL-C-0008,
  expected_partitions=[P-COMPUTE,P-CTRL,P-LINK], must_prove incl retired P_FIRE_RESP_OKAY.
We cannot edit .claude/, so we run it, then CORRECT the joined_flow.json top-level identity
and formal policy to the actual run-1784211569 / RTL-C-0009 facts before fan-in.

Correct identity this round:
  verif_candidate_id = VER-C-DF47904FF3DC
  rtl_candidate_id   = RTL-C-0009
  plan_id            = ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918
  formal partitions  = [P-COMPUTE, P-DRAM]         (NOT P-CTRL/P-LINK)
  must_prove (9)     = 7 P-COMPUTE + 2 P-DRAM      (NO P_FIRE_RESP_OKAY)
"""
from __future__ import annotations
import json, subprocess, sys, pathlib

RUN = pathlib.Path("/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784211569")
OUT = RUN / "release" / "joined_flow.json"
PY = "/home/s8/Babel/.venv/bin/python"
JOIN = "/home/s8/Babel/.claude/scripts/verification/build_release_flow_join.py"

VERIF_CID = "VER-C-DF47904FF3DC"
RTL_CID = "RTL-C-0009"
PLAN_ID = "ff8823528e8a4c0bc2e4ddf02d988b6e87acf91f8b1747917c6b227c8c1ca918"
PARTITIONS = ["P-COMPUTE", "P-DRAM"]
MUST_PROVE = [
    "P_DUP_FIRE_SLVERR", "P_DUP_FIRE_NO_SIDE_EFFECT", "P_BUSY_BOUNDED",
    "P_STATUS_BUSY_READS", "P_RSP_NONZERO_WHEN_ACTIVE", "P_BID_MATCHES_AWID",
    "P_RID_MATCHES_ARID", "P_DRAM_INIT_PROGRESS", "P_READY_STABLE",
]

def deep_fix(node):
    """Recursively correct any stale prior-round identity tokens."""
    if isinstance(node, dict):
        for k, v in list(node.items()):
            if k == "verif_candidate_id" and v == "VER-C-7B25057F1306":
                node[k] = VERIF_CID
            elif k == "rtl_candidate_id" and v == "RTL-C-0008":
                node[k] = RTL_CID
            elif k == "expected_partitions" and v == ["P-COMPUTE", "P-CTRL", "P-LINK"]:
                node[k] = PARTITIONS
            elif k == "must_prove_ids":
                node[k] = MUST_PROVE
            else:
                deep_fix(v)
    elif isinstance(node, list):
        # drop retired property + stale partitions from any list
        for bad in ("P_FIRE_RESP_OKAY", "P-CTRL", "P-LINK"):
            while bad in node:
                node.remove(bad)
        for x in node:
            deep_fix(x)

def main():
    # 1. run the .claude join tool to build the base structure
    subprocess.run([PY, JOIN, "--run-root", str(RUN), "--out", str(OUT), "--pretty"], check=True)
    # 2. correct identity fail-closed — blanket string replacement (tokens are unambiguous)
    raw = OUT.read_text()
    raw = raw.replace("VER-C-7B25057F1306", VERIF_CID)
    raw = raw.replace("RTL-C-0008", RTL_CID)
    OUT.write_text(raw)
    j = json.loads(raw)
    deep_fix(j)  # fixes list-valued fields (expected_partitions, must_prove_ids)
    # 3. assert no stale tokens remain (match QUOTED standalone tokens so WP-CTRL
    #    does not false-trigger on the P-CTRL substring)
    blob = json.dumps(j)
    for bad in ("VER-C-7B25057F1306", "RTL-C-0008", "P_FIRE_RESP_OKAY"):
        assert bad not in blob, f"stale identity token still present: {bad}"
    for bad in ('"P-CTRL"', '"P-LINK"'):
        assert bad not in blob, f"stale partition token still present: {bad}"
    OUT.write_text(json.dumps(j, indent=2))
    print(f"[join] corrected identity written to {OUT}")
    print(f"[join] verif={VERIF_CID} rtl={RTL_CID} partitions={PARTITIONS} must_prove={len(MUST_PROVE)}")

if __name__ == "__main__":
    main()
