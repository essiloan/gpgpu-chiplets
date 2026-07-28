#!/usr/bin/env python3
"""Copy the sealed ARCH-C-0008 contract source-set (118 files) byte-for-byte into the ARCH-C-0009
staging area. Corrections are applied on top of this copy (never on ARCH-C-0008 itself)."""
import hashlib
import json
import shutil
from pathlib import Path

D = Path("/home/s8/Babel/designs/gpgpu_chiplets")
C8 = D / "architecture/candidates/ARCH-C-0008/contract"
DST = Path(__file__).resolve().parent / "contract"


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def main():
    if DST.exists():
        shutil.rmtree(DST)
    n = 0
    for src in sorted(C8.rglob("*")):
        if src.is_file():
            rel = src.relative_to(C8)
            dst = DST / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
            assert sha(src) == sha(dst), f"copy corrupt {rel}"
            n += 1
    print(f"copied {n} files from ARCH-C-0008 into ARCH-C-0009 staging")
    # sanity vs manifest
    man = json.loads((D / "architecture/candidates/ARCH-C-0008/manifest.json").read_text())
    print(f"ARCH-C-0008 manifest file_count={man['file_count']} digest={man['candidate_digest']}")
    assert n == man["file_count"], "file count mismatch"


if __name__ == "__main__":
    main()
