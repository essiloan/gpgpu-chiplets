#!/usr/bin/env python3
"""Assemble the ARCH-C-0008 candidate source-set under successor_ARCH-C-0008/contract/:
  - copy the 44 ARCH-C-0007 contract files BYTE-FOR-BYTE (the 7 revised + 37 unchanged)
  - contract/mas/mas.json  (regenerated deterministically — already present from regen_mas.py)
  - contract/PRD.md         (canonical bytes, unchanged)
  - contract/arch_spec/**   (canonical bytes, unchanged — proven affected-set empty)

Never mutates/re-seals ARCH-C-0007. Prints a byte-preservation proof for the 7 revised files."""
import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
C7 = D / "architecture/generated/successor_normative_ARCH-C-0007/contract"
DST = Path(__file__).resolve().parent / "contract"
CANON = D

REVISED_7 = [
    "modules/mgmt/m01_gpgpu_chiplet_top.json",
    "integration/connection_graph.json",
    "modules/mgmt/m02_clock_reset_manager.json",
    "system/clock_reset_contract.json",
    "modules/mgmt/m03_local_system_controller.json",
    "integration/module_tree.json",
    "integration/authority_registry.json",
]


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    # 1. copy all 44 ARCH-C-0007 contract files byte-for-byte (skip mas/ which we regenerated)
    copied = 0
    for src in sorted(C7.rglob("*")):
        if not src.is_file():
            continue
        rel = src.relative_to(C7)
        # never overwrite the regenerated mas.json (C7 has none anyway)
        dst = DST / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        assert sha(src) == sha(dst), f"copy corrupted {rel}"
        copied += 1
    print(f"1. copied {copied} ARCH-C-0007 contract files byte-for-byte")

    # 2. mas/mas.json already regenerated in place
    mas = DST / "mas/mas.json"
    assert mas.is_file(), "regen_mas.py must run first"
    print(f"2. contract/mas/mas.json present: {sha(mas)[:16]}")

    # 3. PRD.md byte-identical
    prd_src = CANON / "PRD.md"
    prd_dst = DST / "PRD.md"
    shutil.copy2(prd_src, prd_dst)
    assert sha(prd_src) == sha(prd_dst)
    print(f"3. contract/PRD.md carried byte-identical: {sha(prd_dst)[:16]}")

    # 4. arch_spec/** byte-identical (full compat surface; affected-set proven empty)
    n = 0
    for src in sorted((CANON / "arch_spec").rglob("*")):
        if not src.is_file():
            continue
        rel = src.relative_to(CANON / "arch_spec")
        dst = DST / "arch_spec" / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        assert sha(src) == sha(dst), f"arch_spec copy corrupted {rel}"
        n += 1
    print(f"4. contract/arch_spec/** carried byte-identical: {n} files")

    # 5. byte-preservation proof for the 7 revised files (candidate == ARCH-C-0007 sealed)
    print("\n5. 7 revised-file byte-preservation vs ARCH-C-0007 sealed manifest:")
    m7 = json.loads((D / "architecture/candidates/ARCH-C-0007/manifest.json").read_text())
    sealed = {f["path"]: f["sha256"] for f in m7["files"]}
    all_ok = True
    for rel in REVISED_7:
        cand = sha(DST / rel)
        want = sealed.get("contract/" + rel)
        ok = cand == want
        all_ok &= ok
        print(f"   {'OK ' if ok else 'MISMATCH'} {rel}  cand={cand[:12]} sealed={str(want)[:12]}")
    if not all_ok:
        print("BYTE-PRESERVATION FAILED")
        return 1

    # 6. total file inventory
    total = sum(1 for p in DST.rglob("*") if p.is_file())
    print(f"\n6. total candidate source files: {total} (44 contract + PRD + {n} arch_spec + mas)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
