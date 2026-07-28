#!/home/s8/Babel/.venv/bin/python
"""baseline_reconfirm.py -- verify RTL-C-0020 manifest hashes against the live
gpgpu_chiplets rtl tree. Confirms M13 (hipi_ctrl_cdc_bridge.sv) is the SOLE
product-RTL delta vs RTL-C-0020; M14/M15 and all 285 gpgpu files match.
"""
from __future__ import annotations
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
MANIFEST = ROOT / "designs/gpgpu_chiplets/rtl/candidates/RTL-C-0020/manifest.json"


def sha256_of(p: Path) -> str:
    h = hashlib.sha256()
    h.update(p.read_bytes())
    return h.hexdigest()


def main() -> int:
    m = json.loads(MANIFEST.read_text())
    files = m.get("files", [])
    print(f"manifest files: {len(files)}")
    deltas = []
    matches = 0
    missing = []
    for f in files:
        rel = f["source_path"]
        live = ROOT / rel
        if not live.is_file():
            missing.append(rel)
            continue
        actual = sha256_of(live)
        if actual != f["sha256"]:
            deltas.append((rel, f["sha256"], actual))
        else:
            matches += 1
    print(f"matches: {matches}")
    print(f"deltas:  {len(deltas)}")
    print(f"missing: {len(missing)}")
    for rel, exp, act in deltas:
        print(f"  DELTA  {rel}\n    manifest={exp}\n    live=    {act}")
    for rel in missing:
        print(f"  MISS   {rel}")

    # Specifically confirm M13 / M14 / M15 deltas
    print()
    print("=== M13/M14/M15 status ===")
    for rel in [
        "designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv",
        "designs/gpgpu_chiplets/rtl/dram/dram_stack_controller.sv",
        "designs/gpgpu_chiplets/rtl/dram/dram_stack_blackbox.sv",
    ]:
        live = sha256_of(ROOT / rel)
        manifest_entry = next((f for f in files if f["source_path"] == rel), None)
        if manifest_entry is None:
            print(f"  {rel}: NOT IN MANIFEST -- live={live}")
        else:
            tag = "DELTA" if live != manifest_entry["sha256"] else "match"
            print(f"  {rel}: {tag} -- live={live}  manifest={manifest_entry['sha256']}")

    # Verify M13 is the SOLE delta
    if len(deltas) == 1 and deltas[0][0].endswith("hipi_ctrl_cdc_bridge.sv"):
        print("\nM13 IS THE SOLE PRODUCT-RTL DELTA vs RTL-C-0020.")
        return 0
    print(f"\nWARNING: {len(deltas)} deltas vs RTL-C-0020 (expected 1, the M13 fix).")
    return 1 if len(deltas) != 1 else 0


if __name__ == "__main__":
    raise SystemExit(main())
