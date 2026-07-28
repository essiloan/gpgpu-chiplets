#!/usr/bin/env python3
"""Verify the adjudication artifact parses + ARCH-C-0008 and canonical bytes untouched."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
ART = D / "architecture/generated/successor_ARCH-C-0008/adjudication/interface_semantics_adjudication.json"


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


ok = True
a = json.loads(ART.read_text())
print("artifact parses: OK")
print("verdict_tally:", a["verdict_tally"])
assert a["verdict_tally"]["REALIZE"] == 0
assert a["verdict_tally"]["NORMATIVE_FAIL_CLOSED"] == 3
assert a["verdict_tally"]["EVIDENCE_DEFERRED"] == 4
assert len(a["decision_matrix"]) == 7
print("decision_matrix: 7 items, tally consistent")

# canonical untouched
canon = {
    "mas/mas.json": "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c",
    "PRD.md": "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392",
}
for rel, want in canon.items():
    got = sha(D / rel)
    print(f"canonical {rel} unchanged: {got == want}")
    ok &= got == want

# ARCH-C-0008 immutable
r = subprocess.run([sys.executable, str(ROOT / ".claude/scripts/architecture_candidate.py"),
                    "--root", str(ROOT), "--design", "gpgpu_chiplets",
                    "verify-integrity", "--candidate-id", "ARCH-C-0008"],
                   capture_output=True, text=True)
c8 = r.returncode == 0 and '"digest_match": true' in r.stdout
print("ARCH-C-0008 integrity digest_match:", c8)
ok &= c8

print("\nadjudication artifact sha256:", sha(ART))
print("VERDICT:", "ROUND CLEAN" if ok else "FAIL")
sys.exit(0 if ok else 1)
