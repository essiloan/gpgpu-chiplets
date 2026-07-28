#!/home/s8/Babel/.venv/bin/python
"""Seal RTL-C-0028 from the canonical source-set manifest (304 LIVE files).

Deterministic: sources come straight from rtl/source_manifest.json (the compile set of
record), never hand-fabricated. src_root = designs/gpgpu_chiplets so sealed relpaths are
rtl/... and cbb/rtl/... (matching the RTL-C-0027 lineage). Predecessor RTL-C-0027,
mas_set_id mas-fa77ab3aa8878954ccf5555c, design_iteration 7.
"""
from __future__ import annotations
import json
import sys
from pathlib import Path

REPO = Path("/home/s8/Babel")
DESIGN = REPO / "designs" / "gpgpu_chiplets"
MANIFEST = DESIGN / "rtl" / "source_manifest.json"

sys.path.insert(0, str(REPO / ".claude" / "scripts"))
import rtl_candidate  # noqa: E402

man = json.loads(MANIFEST.read_text())
sources = [str(DESIGN / f["path"]) for f in man["files"]]
assert len(sources) == 304, f"expected 304 sources, got {len(sources)}"

result = rtl_candidate.seal(
    str(REPO), "gpgpu_chiplets",
    sources=sources,
    mas_set_id="mas-fa77ab3aa8878954ccf5555c",
    src_root=str(DESIGN),
    work_package_ids=["WP-integration-RTL-C-0028"],
    design_iteration=7,
)
print(json.dumps({
    "rtl_candidate_id": result["rtl_candidate_id"],
    "candidate_digest": result["candidate_digest"],
    "mas_set_id": result["mas_set_id"],
    "file_count": result["file_count"],
    "design_iteration": result["design_iteration"],
    "sealed_at": result["sealed_at"],
}, indent=2))
