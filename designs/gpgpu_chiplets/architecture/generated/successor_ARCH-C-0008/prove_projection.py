#!/usr/bin/env python3
"""Prove the candidate-local projection map is NONEMPTY and includes canonical mas/mas.json plus
every intended PRD/arch_spec output. Uses the REAL promote projection function (_canonical_rel)
imported from the harness promoter — no reimplementation."""
import importlib.util
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
DST = Path(__file__).resolve().parent / "contract"

# import the actual promoter's _canonical_rel (single source of truth for the projection map)
spec = importlib.util.spec_from_file_location(
    "promote_arch", ROOT / ".claude/scripts/promote_architecture_candidate.py")
promo = importlib.util.module_from_spec(spec)
spec.loader.exec_module(promo)
canonical_rel = promo._canonical_rel

# enumerate the candidate source files as sealed manifest paths (contract/<rel>)
proj = {}
left_in_candidate = []
for p in sorted(DST.rglob("*")):
    if not p.is_file():
        continue
    manifest_path = "contract/" + str(p.relative_to(DST))
    dest = canonical_rel(manifest_path)
    if dest is None:
        left_in_candidate.append(manifest_path)
    else:
        proj[manifest_path] = dest

print(f"projection map size: {len(proj)} (nonempty: {bool(proj)})")
print(f"files left in-candidate (no compat dest): {len(left_in_candidate)}")

# required: mas/mas.json must project
mas_ok = any(d == "mas/mas.json" for d in proj.values())
print(f"\ncanonical mas/mas.json projected: {mas_ok}")

# PRD.md must project
prd_ok = "PRD.md" in proj.values()
print(f"canonical PRD.md projected: {prd_ok}")

# every arch_spec source must project to arch_spec/<same tail>
archspec_srcs = [k for k in proj if k.startswith("contract/arch_spec/")]
archspec_bad = [k for k in archspec_srcs if proj[k] != "arch_spec/" + k[len("contract/arch_spec/"):]]
print(f"arch_spec files projected: {len(archspec_srcs)}, mis-mapped: {len(archspec_bad)}")

# show the compat destinations
print("\nprojection destinations (compat surface):")
dests = sorted(set(proj.values()))
for d in dests[:6]:
    print("  ", d)
if len(dests) > 6:
    print(f"   ... and {len(dests)-6} more arch_spec/** dests")

# sanity: the 44 contract/* module/system/integration files must NOT project (left in candidate)
contract_only = [k for k in left_in_candidate]
print(f"\ncontract-only (correctly left in candidate): {len(contract_only)} "
      f"(expect 44 sealed contract files)")

fails = []
if not proj:
    fails.append("EMPTY projection map")
if not mas_ok:
    fails.append("mas/mas.json not projected")
if not prd_ok:
    fails.append("PRD.md not projected")
if archspec_bad:
    fails.append(f"arch_spec mis-mapped: {archspec_bad}")
if len(contract_only) != 44:
    fails.append(f"expected 44 contract-only files, got {len(contract_only)}")

print("\nVERDICT:", "NONEMPTY + COMPLETE" if not fails else f"FAILS: {fails}")
sys.exit(1 if fails else 0)
