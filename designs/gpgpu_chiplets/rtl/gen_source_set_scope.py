#!/home/s8/Babel/.venv/bin/python
"""Deterministically derive a SCOPED source-set ownership manifest from the canonical
rtl_ownership_manifest.json for the RTL-C-0028 integration build.

Why: rtl_source_manifest.py build walks each set's path_glob. The canonical manifest has
two globs that over-match archived/evidence bytes on disk (not part of the LIVE compile set):

  1. rtl_harness_artifacts  path_glob "rtl/**"   -> sweeps 6391 archived .sv under
     rtl/candidates/**, rtl/static*/**, rtl/report*/**, rtl/work_packages/** (27 archived
     candidate snapshots) -> ~318 duplicate module names.
  2. generated_* sets use "rtl/<unit>/**" (recursive) -> generated_ctrl "rtl/ctrl/**" also
     pulls the nested repro/mutation tree rtl/ctrl/M13_repro_RTL-C-0021/** (19 TB+mutation .sv).

This transform is SURGICAL and preserves every set's set_id / permission / owner_role
(so classify() still tags each live file identically):
  * frozen_gpgpu_core  rtl/gpgpu/**            -> KEPT (nested; the 285-file frozen core)
  * reused_cbb         cbb/rtl/..._cbb.sv      -> KEPT (single literal file)
  * authorized_dram + all generated_* :  "rtl/<unit>/**" -> "rtl/<unit>/*.sv"
      (single-level: keeps the flat live unit files, drops nested repro/mutation dirs)
  * rtl_harness_artifacts (rtl/**), architecture_inputs, mas_inputs -> DROPPED
      (pure archive/evidence/read-only-input catch-alls; contribute no LIVE compile source)

Result: the LIVE 304-file set that RTL-C-0027 sealed, 0 duplicate module definitions.
"""
from __future__ import annotations
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
CANON = HERE / "rtl_ownership_manifest.json"
OUT = HERE / "source_set_scope_manifest.json"

# sets that only ever hold archive / evidence / read-only inputs (no LIVE compile source)
DROP_SETS = {"rtl_harness_artifacts", "architecture_inputs", "mas_inputs"}

m = json.loads(CANON.read_text(encoding="utf-8"))
scoped_sets = []
for s in m.get("source_sets", []):
    sid = s.get("set_id")
    if sid in DROP_SETS:
        continue
    glob = s.get("path_glob", "")
    # tighten recursive unit globs (rtl/<unit>/**) to single-level (rtl/<unit>/*.sv),
    # EXCEPT the frozen gpgpu core which is legitimately nested.
    if sid != "frozen_gpgpu_core" and glob.endswith("/**"):
        s = {**s, "path_glob": glob[:-3] + "/*.sv",
             "scope_note": f"tightened from '{glob}' to single-level for LIVE compile set"}
    scoped_sets.append(s)

scoped = {
    "schema_version": m.get("schema_version", "1.0"),
    "manifest_id": (m.get("manifest_id") or "OM") + "-scoped-RTL-C-0028",
    "design_name": m.get("design_name"),
    "derived_from": m.get("manifest_id"),
    "scope_purpose": "LIVE source-set only (archive/evidence/read-only-input globs removed); "
                     "feeds rtl_source_manifest.py build for RTL-C-0028",
    "source_sets": scoped_sets,
}
OUT.write_text(json.dumps(scoped, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"wrote {OUT} with {len(scoped_sets)} source sets")
for s in scoped_sets:
    print(f"  {s['set_id']:22s} {s['path_glob']}")
