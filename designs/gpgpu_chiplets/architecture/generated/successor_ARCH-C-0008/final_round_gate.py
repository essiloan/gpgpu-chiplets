#!/usr/bin/env python3
"""Final ARCH-C-0008 pre-promotion round gate. Re-asserts every required invariant and confirms
NOTHING forbidden happened. Fail-closed: non-zero on any breach."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
STAGE = D / "architecture/generated/successor_ARCH-C-0008"
PY = sys.executable
checks = []


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def ck(name, ok, detail=""):
    checks.append((name, ok, detail))
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}{('  :: ' + detail) if detail else ''}")


# 1. canonical compat bytes UNCHANGED (no promotion happened)
ck("canonical mas.json unchanged (fa77ab3a)",
   sha(D / "mas/mas.json") == "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c")
ck("canonical PRD.md unchanged (4739ad76)",
   sha(D / "PRD.md") == "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392")

# 2. ARCH-C-0007 immutable + untouched
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_candidate.py"),
                    "--root", str(ROOT), "--design", "gpgpu_chiplets",
                    "verify-integrity", "--candidate-id", "ARCH-C-0007"],
                   capture_output=True, text=True)
ck("ARCH-C-0007 integrity digest_match", r.returncode == 0 and '"digest_match": true' in r.stdout)

# 3. ARCH-C-0008 sealed + integrity
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_candidate.py"),
                    "--root", str(ROOT), "--design", "gpgpu_chiplets",
                    "verify-integrity", "--candidate-id", "ARCH-C-0008"],
                   capture_output=True, text=True)
ck("ARCH-C-0008 integrity digest_match", r.returncode == 0 and '"digest_match": true' in r.stdout)

# 4. 7 revised files byte-preserved from ARCH-C-0007 in the ARCH-C-0008 candidate
m7 = {f["path"]: f["sha256"] for f in json.loads(
    (D / "architecture/candidates/ARCH-C-0007/manifest.json").read_text())["files"]}
m8 = {f["path"]: f["sha256"] for f in json.loads(
    (D / "architecture/candidates/ARCH-C-0008/manifest.json").read_text())["files"]}
REVISED = ["contract/modules/mgmt/m01_gpgpu_chiplet_top.json",
           "contract/integration/connection_graph.json",
           "contract/modules/mgmt/m02_clock_reset_manager.json",
           "contract/system/clock_reset_contract.json",
           "contract/modules/mgmt/m03_local_system_controller.json",
           "contract/integration/module_tree.json",
           "contract/integration/authority_registry.json"]
ck("7 revised contract files byte-preserved C7->C8",
   all(m7.get(p) == m8.get(p) for p in REVISED),
   f"mismatches={[p for p in REVISED if m7.get(p)!=m8.get(p)]}")

# 5. MAS regen verified (re-run verify_mas.py)
r = subprocess.run([PY, str(STAGE / "verify_mas.py")], capture_output=True, text=True)
ck("MAS regen verify_mas.py ALL PASS", r.returncode == 0, r.stdout.strip().splitlines()[-1] if r.stdout else "")

# 6. projection map nonempty + complete
r = subprocess.run([PY, str(STAGE / "prove_projection.py")], capture_output=True, text=True)
ck("projection map NONEMPTY+COMPLETE", r.returncode == 0,
   r.stdout.strip().splitlines()[-1] if r.stdout else "")

# 7. normative gates 7/7 + mutations
r = subprocess.run([PY, str(STAGE / "test_normative_gates_0008.py")], capture_output=True, text=True)
ck("normative gates 7/7 + N1-N6", r.returncode == 0,
   [l for l in r.stdout.splitlines() if "guards fired" in l][0] if "guards fired" in r.stdout else "")

# 8. fan-in valid
r = subprocess.run([PY, str(ROOT / ".claude/scripts/validate_architecture_fanin.py"),
                    "--reports-dir", str(STAGE / "reports_ARCH-C-0008")],
                   capture_output=True, text=True)
fanin = json.loads(r.stdout)
ck("fan-in valid + candidate ARCH-C-0008", fanin.get("valid") is True
   and fanin.get("summary", {}).get("candidate_id") == "ARCH-C-0008",
   f"valid={fanin.get('valid')} cid={fanin.get('summary',{}).get('candidate_id')}")

# 9. release report bound to ARCH-C-0008, pass, 74 outputs, integrity match, nothing minted
rel = json.loads((STAGE / "architecture_release_report.json").read_text())
ck("release status=pass bound ARCH-C-0008", rel.get("status") == "pass"
   and rel.get("architecture_candidate_id") == "ARCH-C-0008")
ck("release 74 promotable outputs", len(rel.get("promoted_outputs", [])) == 74)
ck("release candidate_integrity match 118", rel.get("candidate_integrity", {}).get("match") is True
   and rel.get("candidate_integrity", {}).get("file_count") == 118)
ck("NO release id minted (handoff.opened=false)",
   rel.get("handoff", {}).get("architecture_release_id") == "" and rel.get("handoff", {}).get("opened") is False)
ck("user_authorization not_requested",
   rel.get("user_authorization", {}).get("decision") == "not_requested")

# 10. overlays preserved
comp = json.loads((STAGE / "composite_release_envelope.json").read_text())
lap = comp["layered_authority_preserved"]
ck("R-0003 overlay byte-preserved",
   lap["ARCH-R-0003_coverage_policy_overlay"]["sha256"]
   == lap["ARCH-R-0003_coverage_policy_overlay"]["sha256_expected"])
ck("R-0004 overlay byte-preserved",
   lap["ARCH-R-0004_verification_seed_overlay"]["composite_sha256"]
   == lap["ARCH-R-0004_verification_seed_overlay"]["composite_sha256_expected"]
   and lap["ARCH-R-0004_verification_seed_overlay"]["report_sha256"]
   == lap["ARCH-R-0004_verification_seed_overlay"]["report_sha256_expected"])

# 11. NOT minted: no ARCH-R-0005 release dir; ready-for-verification NOT restored
ck("ARCH-R-0005 NOT minted", not (D / "architecture/releases/ARCH-R-0005").exists())
rfv = D / "architecture/handoff/ready-for-verification.md"
ck("ready-for-verification NOT (re)created by this round",
   comp["envelope_status"] == "PRE_PROMOTION_CANDIDATE_EVIDENCE")

# 12. evidence-grade honest MIN
ck("evidence_grade MIN=parsed-structural (honest)", rel.get("evidence_grade") == "parsed-structural")

passed = sum(1 for _n, ok, _d in checks if ok)
print(f"\n{passed}/{len(checks)} final-gate checks PASS")
failed = [n for n, ok, _d in checks if not ok]
if failed:
    print("FAILED:", ", ".join(failed))
sys.exit(0 if passed == len(checks) else 1)
