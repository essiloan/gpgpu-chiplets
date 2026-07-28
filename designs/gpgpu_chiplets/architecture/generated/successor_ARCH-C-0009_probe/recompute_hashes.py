#!/usr/bin/env python3
"""Recompute all anchor hashes before editing (ARCH-C-0009 correction round). Read-only."""
import hashlib
import json
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
ADJ = D / "architecture/generated/successor_ARCH-C-0008/adjudication"


def sha(p):
    p = Path(p)
    return hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else "MISSING"


print("=== anchor hashes (recomputed live) ===")
targets = {
    "ARCH-C-0008 manifest": D / "architecture/candidates/ARCH-C-0008/manifest.json",
    "new_findings_register": ADJ / "new_findings_register.json",
    "adjudication_corrected": ADJ / "interface_semantics_adjudication_corrected.json",
    "adjudication_v1": ADJ / "interface_semantics_adjudication.json",
    "validator_findings": ADJ / "validator_findings.json",
    "phase1_adjudication": D / "rtl/reports/audits/RTL-C-0027/phase1_adjudication.json",
    "canonical mas.json": D / "mas/mas.json",
    "canonical PRD.md": D / "PRD.md",
    "R-0003 release_report": D / "architecture/releases/ARCH-R-0003/architecture_release_report.json",
    "R-0004 release_report": D / "architecture/releases/ARCH-R-0004/architecture_release_report.json",
    "R-0004 composite": D / "architecture/releases/ARCH-R-0004/composite_release_envelope.json",
    "C8 regen mas": D / "architecture/generated/successor_ARCH-C-0008/contract/mas/mas.json",
}
for name, p in targets.items():
    print(f"  {sha(p)[:20]}  {name}")

print("\n=== harness endpoint gate present? (prior round dependency) ===")
for f in ["architecture_endpoint_check.py", "validate_architecture_fanin.py"]:
    p = ROOT / ".claude/scripts" / f
    print(f"  {'OK' if p.is_file() else 'MISSING'}  {f}  sha={sha(p)[:16]}")
sch = ROOT / ".claude/schemas/architecture_endpoint_report.schema.json"
print(f"  {'OK' if sch.is_file() else 'MISSING'}  architecture_endpoint_report.schema.json")

print("\n=== ARCH-C-0008 candidate digest + immutability ===")
m = json.loads((D / "architecture/candidates/ARCH-C-0008/manifest.json").read_text())
print(f"  digest={m['candidate_digest']} files={m['file_count']} immutable={m['immutable']}")

print("\n=== candidate dirs (next id) ===")
print("  ", sorted(p.name for p in (D / "architecture/candidates").glob("ARCH-C-*")))
