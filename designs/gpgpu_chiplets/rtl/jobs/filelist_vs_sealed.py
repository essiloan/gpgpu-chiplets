#!/home/s8/Babel/.venv/bin/python
"""Deterministic: hash each live-disk file_list.f entry, compare to sealed RTL-C-0028 manifest.
Read-only. Prints JSON verdict; rc=0 iff every file_list entry's live bytes == sealed bytes AND
the file_list set == sealed set (304)."""
import hashlib, json, sys
from pathlib import Path
REPO=Path("/home/s8/Babel")
DESIGN=REPO/"designs/gpgpu_chiplets"
FL=DESIGN/"rtl/file_list.f"
MAN=DESIGN/"rtl/candidates/RTL-C-0028/manifest.json"

def sha(p):
    h=hashlib.sha256()
    h.update(Path(p).read_bytes())
    return h.hexdigest()

man=json.loads(MAN.read_text())
# sealed keyed by source_path (live-disk path) and by relpath
sealed_by_src={e["source_path"]:e["sha256"] for e in man["files"]}
sealed_by_rel={e["path"]:e["sha256"] for e in man["files"]}

entries=[]
for line in FL.read_text().splitlines():
    s=line.strip()
    if not s or s.startswith("//") or s.startswith("#"):
        continue
    entries.append(s)

mismatches=[]; missing=[]; not_in_sealed=[]
for rel in entries:
    live=(REPO/rel).resolve()
    if not live.is_file():
        missing.append(rel); continue
    lsha=sha(live)
    key=str(live)
    if key in sealed_by_src:
        if sealed_by_src[key]!=lsha:
            mismatches.append({"path":rel,"live":lsha,"sealed":sealed_by_src[key]})
    else:
        not_in_sealed.append(rel)

sealed_srcs=set(sealed_by_src)
fl_srcs={str((REPO/r).resolve()) for r in entries}
sealed_not_in_fl=sorted(sealed_srcs-fl_srcs)

verdict = (not mismatches and not missing and not not_in_sealed
           and not sealed_not_in_fl and len(entries)==man["file_count"])
out={
 "candidate":"RTL-C-0028",
 "candidate_digest":man["candidate_digest"],
 "file_list_entries":len(entries),
 "sealed_file_count":man["file_count"],
 "mismatches":mismatches,
 "missing_on_disk":missing,
 "in_filelist_not_sealed":not_in_sealed,
 "sealed_not_in_filelist":sealed_not_in_fl,
 "changed_8_check":{},
 "verdict":"pass" if verdict else "fail",
}
# verify the 8 changed files are present + hash to sealed
changed=[
 "rtl/io/axi_mem_fabric_2m1s.sv","rtl/io/hipi_mem_cdc_bridge.sv",
 "rtl/ctrl/security_policy_agent.sv","rtl/ctrl/local_system_controller.sv",
 "rtl/ctrl/gpgpu_subsystem_wrapper.sv","rtl/ctrl/gpgpu_mem_cdc_bridge.sv",
 "rtl/dft/dft_scan_mbist_controller.sv","rtl/top/gpgpu_chiplet_top.sv"]
for c in changed:
    live=DESIGN/c
    key=str(live.resolve())
    out["changed_8_check"][c]={
        "live_sha256": sha(live) if live.is_file() else None,
        "sealed_sha256": sealed_by_src.get(key),
        "match": (live.is_file() and sealed_by_src.get(key)==sha(live)),
    }
print(json.dumps(out,indent=2))
sys.exit(0 if verdict else 1)
