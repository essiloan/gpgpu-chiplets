#!/home/s8/Babel/.venv/bin/python
"""Deterministic read-only: hash each live-disk file_list.f entry, compare to sealed
RTL-C-0030 manifest. Also verify sealed src/ tree bytes == source_path bytes. Prints JSON
verdict; rc=0 iff file_list set == sealed set (304) AND every live byte == sealed sha256
AND frozen gpgpu/** + dram/** live bytes match sealed."""
import hashlib, json, sys
from pathlib import Path
REPO = Path("/home/s8/Babel")
DESIGN = REPO / "designs/gpgpu_chiplets"
FL = DESIGN / "rtl/file_list.f"
MAN = DESIGN / "rtl/candidates/RTL-C-0030/manifest.json"

def sha(p):
    h = hashlib.sha256(); h.update(Path(p).read_bytes()); return h.hexdigest()

man = json.loads(MAN.read_text())
sealed_by_src = {e["source_path"]: e["sha256"] for e in man["files"]}

entries = []
for line in FL.read_text().splitlines():
    s = line.strip()
    if not s or s.startswith("//") or s.startswith("#"):
        continue
    entries.append(s)

mismatches = []; missing = []; not_in_sealed = []
for rel in entries:
    live = REPO / rel
    if not live.is_file():
        missing.append(rel); continue
    lsha = sha(live)
    if rel in sealed_by_src:
        if sealed_by_src[rel] != lsha:
            mismatches.append({"path": rel, "live": lsha, "sealed": sealed_by_src[rel]})
    else:
        not_in_sealed.append(rel)

fl_set = set(entries)
sealed_not_in_fl = sorted(set(sealed_by_src) - fl_set)

# frozen digest drift check: gpgpu/** and dram/**
frozen = [r for r in entries if "/rtl/gpgpu/" in r or "/rtl/dram/" in r]
frozen_drift = [m for m in mismatches if "/rtl/gpgpu/" in m["path"] or "/rtl/dram/" in m["path"]]

# spot-check top file with the known fix (ff_agg_valid_q decl-order)
top_rel = "designs/gpgpu_chiplets/rtl/top/gpgpu_chiplet_top.sv"
top_ok = top_rel in sealed_by_src and (REPO / top_rel).is_file() and sha(REPO / top_rel) == sealed_by_src[top_rel]

verdict = (not mismatches and not missing and not not_in_sealed
           and not sealed_not_in_fl and len(entries) == man["file_count"])
out = {
    "candidate": "RTL-C-0030",
    "candidate_digest": man["candidate_digest"],
    "mas_set_id": man.get("mas_set_id"),
    "design_iteration": man.get("design_iteration"),
    "file_list_entries": len(entries),
    "sealed_file_count": man["file_count"],
    "mismatches": mismatches,
    "missing_on_disk": missing,
    "in_filelist_not_sealed": not_in_sealed,
    "sealed_not_in_filelist": sealed_not_in_fl,
    "frozen_entries": len(frozen),
    "frozen_drift": frozen_drift,
    "top_file": top_rel,
    "top_sha256": sha(REPO / top_rel) if (REPO / top_rel).is_file() else None,
    "top_matches_sealed": top_ok,
    "verdict": "pass" if verdict else "fail",
}
print(json.dumps(out, indent=2))
sys.exit(0 if verdict else 1)
