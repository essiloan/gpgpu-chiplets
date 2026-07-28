#!/usr/bin/env python3
"""Final ARCH-C-0009 round gate: re-assert every invariant + negative mutations + immutability."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
STAGE = D / "architecture/generated/successor_ARCH-C-0009"
RD = STAGE / "reports_ARCH-C-0009"
PY = sys.executable
ck = []


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def c(name, ok, d=""):
    ck.append((name, ok, d))
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}{('  :: '+d) if d and not ok else ''}")


# endpoint gate pass 0C/0H
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_endpoint_check.py"), "--root", str(ROOT),
                    "--design", "gpgpu_chiplets", "--candidate-id", "ARCH-C-0009"], capture_output=True, text=True)
ep = json.loads(r.stdout)
c("endpoint_gate_pass_0C_0H", ep["status"] == "pass" and ep["endpoint_summary"]["critical"] == 0
  and ep["endpoint_summary"]["high"] == 0, ep["endpoint_summary"]["text"])

# fan-in 12/12 valid
r = subprocess.run([PY, str(ROOT / ".claude/scripts/validate_architecture_fanin.py"),
                    "--reports-dir", str(RD)], capture_output=True, text=True)
fi = json.loads(r.stdout)
c("fanin_valid_12", fi["valid"] and fi["summary"]["checks_passed"] == 12,
  f"{fi['summary']['checks_passed']}/12")
c("fanin_endpoint_check_present", any(x["name"] == "endpoint_gate_present_and_pass" and x["pass"]
                                      for x in fi["checks"]))

# release pass, 74 outputs, integrity, nothing minted
rel = json.loads((STAGE / "architecture_release_report.json").read_text())
c("release_pass_74", rel["status"] == "pass" and len(rel.get("promoted_outputs", [])) == 74)
c("release_integrity", rel["candidate_integrity"]["match"] is True and rel["candidate_integrity"]["file_count"] == 118)
c("release_nothing_minted", rel["handoff"]["architecture_release_id"] == "" and rel["handoff"]["opened"] is False)

# closure register 10/10, 0 P0 open, non-empty obligations
cr = json.loads((STAGE / "closure_register.json").read_text())
c("closure_10_findings", len(cr["findings"]) == 10)
c("closure_no_p0_open", all(not (f["sev"] == "P0" and f["disposition"] == "OPEN") for f in cr["findings"]))
c("closure_p0_defined", all(f["disposition"] != "OPEN" for f in cr["findings"] if f["sev"] == "P0"))
env = json.loads((STAGE / "composite_release_envelope.json").read_text())
c("envelope_obligations_nonempty", env["residual_obligation_count"] > 0)
c("envelope_pre_promotion", env["envelope_status"] == "PRE_PROMOTION_CANDIDATE_EVIDENCE")

# immutability + canonical untouched
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_candidate.py"), "--root", str(ROOT),
                    "--design", "gpgpu_chiplets", "verify-integrity", "--candidate-id", "ARCH-C-0008"],
                   capture_output=True, text=True)
c("ARCH-C-0008_immutable", '"digest_match": true' in r.stdout)
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_candidate.py"), "--root", str(ROOT),
                    "--design", "gpgpu_chiplets", "verify-integrity", "--candidate-id", "ARCH-C-0009"],
                   capture_output=True, text=True)
c("ARCH-C-0009_sealed_intact", '"digest_match": true' in r.stdout)
c("canonical_mas_unchanged", sha(D / "mas/mas.json") == "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c")
c("canonical_prd_unchanged", sha(D / "PRD.md") == "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392")

# overlays byte-for-byte
c("overlay_R0003", sha(D / "architecture/releases/ARCH-R-0003/architecture_release_report.json")
  == "c79d5d4d9c4bf29c9991b8a507c255d4ad42cbbf86e5b372252003f49b5f89db")
c("overlay_R0004_composite", sha(D / "architecture/releases/ARCH-R-0004/composite_release_envelope.json")
  == "5d1461c5e5828dfc5ad072b46cd3939bb805f5ecd92a7548ef337817fe99fc09")

# no ARCH-R-0005 minted
c("no_release_minted", not (D / "architecture/releases/ARCH-R-0005").exists())

# NEGATIVE MUTATION: flip a firewall edge to a non-existent M10 sink in a scratch copy -> gate CRITICAL
import tempfile, shutil  # noqa: E402
tmp = Path(tempfile.mkdtemp(prefix="c9mut_"))
mroot = tmp / "designs/gpgpu_chiplets/architecture/candidates/ARCH-C-0009"
shutil.copytree(D / "architecture/candidates/ARCH-C-0009", mroot)
cg_p = mroot / "contract/integration/connection_graph.json"
cg = json.loads(cg_p.read_text())
for e in cg["connections"]:
    if e.get("dest_module") == "M10" and "firewall" in e.get("dest_port", ""):
        e["dest_port"] = "firewall_ghost_zzz"
        break
cg_p.write_text(json.dumps(cg))
# recompute manifest sha for the mutated file so integrity passes (we test the GATE, not integrity)
man = json.loads((mroot / "manifest.json").read_text())
for f in man["files"]:
    if f["path"].endswith("connection_graph.json"):
        f["sha256"] = sha(cg_p)
(mroot / "manifest.json").write_text(json.dumps(man))
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_endpoint_check.py"), "--root", str(tmp),
                    "--design", "gpgpu_chiplets", "--candidate-id", "ARCH-C-0009"], capture_output=True, text=True)
mep = json.loads(r.stdout)
c("NEG_firewall_ghost_caught", mep["status"] == "fail" and mep["endpoint_summary"]["critical"] >= 1,
  f"status={mep['status']} C={mep['endpoint_summary'].get('critical')}")

passed = sum(1 for _n, ok, _d in ck if ok)
print(f"\n{passed}/{len(ck)} final-gate checks PASS")
failed = [n for n, ok, _d in ck if not ok]
if failed:
    print("FAILED:", ", ".join(failed))
print("candidate dirs:", sorted(p.name for p in (D / "architecture/candidates").glob("ARCH-C-*")))
sys.exit(0 if passed == len(ck) else 1)
