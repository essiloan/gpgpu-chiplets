#!/usr/bin/env python3
"""Read-only probes for the ARCH-C-0008 successor round. No spine mutation.
Prints: MAS schema shape, overlay byte hashes to preserve, and the mas delta targets."""
import json
import hashlib
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"


def sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


print("=== mas.schema.json shape ===")
s = json.loads((ROOT / ".claude/schemas/mas.schema.json").read_text())
print("required:", s.get("required"))
print("additionalProperties:", s.get("additionalProperties"))
print("top props:", list(s.get("properties", {}).keys()))
mi = s.get("properties", {}).get("modules", {}).get("items", {})
print("module item required:", mi.get("required"))
print("module additionalProperties:", mi.get("additionalProperties"))
conn = s.get("properties", {}).get("connections", {}).get("items", {})
print("connection item required:", conn.get("required"))
print("connection additionalProperties:", conn.get("additionalProperties"))

print("\n=== overlay byte hashes to PRESERVE ===")
for rel in [
    "architecture/releases/ARCH-R-0003/architecture_release_report.json",
    "architecture/releases/ARCH-R-0004/architecture_release_report.json",
    "architecture/releases/ARCH-R-0004/composite_release_envelope.json",
    "architecture/releases/ARCH-R-0003/composite_release_envelope.json",
]:
    p = D / rel
    print(f"  {'OK ' if p.exists() else 'MISS'} {sha(p) if p.exists() else '-':<64} {rel}")

print("\n=== canonical compat byte hashes (pre-round) ===")
for rel in ["mas/mas.json", "PRD.md"]:
    p = D / rel
    print(f"  {sha(p)}  {rel}")

print("\n=== ARCH-C-0007 candidate digest (must stay immutable) ===")
m = json.loads((D / "architecture/candidates/ARCH-C-0007/manifest.json").read_text())
print("  digest:", m["candidate_digest"], "files:", m["file_count"], "immutable:", m["immutable"])
