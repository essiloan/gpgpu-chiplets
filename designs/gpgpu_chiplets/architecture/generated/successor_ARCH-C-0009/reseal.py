#!/usr/bin/env python3
"""Remove the premature ARCH-C-0009 seal (built before MAS regen) and re-seal with the corrected
MAS. ARCH-C-0009 is this round's own unpromoted candidate — safe to re-seal. NEVER touches C8."""
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
CAND = ROOT / "designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0009"
if CAND.exists():
    shutil.rmtree(CAND)
    print("removed premature ARCH-C-0009 seal")
rc = subprocess.run(["bash", str(Path(__file__).resolve().parent / "seal_candidate.sh")],
                    capture_output=True, text=True, cwd=str(ROOT))
print(rc.stdout[-400:])
if rc.returncode != 0:
    print("SEAL FAILED:", rc.stderr[-500:])
sys.exit(rc.returncode)
