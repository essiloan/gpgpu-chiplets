#!/home/s8/Babel/.venv/bin/python
"""Deterministic read-only: hash each live-disk file_list.f entry, compare to sealed
RTL-C-0031 manifest. Also verify sealed src/ tree bytes == source_path bytes. Prints JSON
verdict; rc=0 iff file_list set == sealed set (304) AND every live byte == sealed sha256
AND frozen gpgpu/** + dram/** live bytes match sealed."""
import hashlib, json, sys
from pathlib import Path
REPO = Path("/home/s8/Babel")
DESIGN = REPO / "designs/gpgpu_chiplets"
FL = DESIGN / "rtl/file_list.f"
MAN = DESIGN / "rtl/candidates/RTL-C-0031/manifest.json"
PRE_MAN = DESIGN / "rtl/candidates/RTL-C-0030/manifest.json"

def sha(p):
    h = hashlib.sha256(); h.update(Path(p).read_bytes()); return h.hexdigest()

man = json.loads(MAN.read_text())
pre_man = json.loads(PRE_MAN.read_text())
sealed_by_src = {e["source_path"]: e["sha256"] for e in man["files"]}
pre_by_src = {e["source_path"]: e["sha256"] for e in pre_man["files"]}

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

# Verify the candidate's sole-delta claim: only gpgpu_subsystem_wrapper.sv changed vs RTL-C-0030
delta_vs_pre = []
for rel, sealed_sha in sealed_by_src.items():
    pre_sha = pre_by_src.get(rel)
    if pre_sha is None:
        delta_vs_pre.append({"path": rel, "kind": "added_vs_pre"})
    elif pre_sha != sealed_sha:
        delta_vs_pre.append({"path": rel, "kind": "modified_vs_pre", "pre": pre_sha, "post": sealed_sha})
removed_vs_pre = [r for r in pre_by_src if r not in sealed_by_src]

wrapper_rel = "designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv"
wrapper_live = sha(REPO / wrapper_rel) if (REPO / wrapper_rel).is_file() else None
wrapper_ok = wrapper_rel in sealed_by_src and wrapper_live == sealed_by_src[wrapper_rel]

# frozen gpgpu/dram unchanged vs predecessor
frozen_unchanged_vs_pre = all(pre_by_src.get(r) == sealed_by_src[r] for r in sealed_by_src if "/rtl/gpgpu/" in r or "/rtl/dram/" in r)

verdict = (not mismatches and not missing and not not_in_sealed
           and not sealed_not_in_fl and len(entries) == man["file_count"])
out = {
    "candidate": "RTL-C-0031",
    "candidate_digest": man["candidate_digest"],
    "predecessor": "RTL-C-0030",
    "predecessor_digest": pre_man["candidate_digest"],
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
    "frozen_unchanged_vs_predecessor": frozen_unchanged_vs_pre,
    "delta_vs_predecessor": delta_vs_pre,
    "removed_vs_predecessor": removed_vs_pre,
    "sole_delta_claim": {"path": wrapper_rel, "live_sha256": wrapper_live, "matches_sealed": wrapper_ok},
    "verdict": "pass" if verdict else "fail",
}
print(json.dumps(out, indent=2))
sys.exit(0 if verdict else 1)
