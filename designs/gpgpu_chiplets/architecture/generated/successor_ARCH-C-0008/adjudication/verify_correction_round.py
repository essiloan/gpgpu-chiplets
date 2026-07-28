#!/usr/bin/env python3
"""Final gate for the correction round: artifacts parse, validator + mutations reproduce,
ARCH-C-0008 immutable, canonical untouched, new findings kept as a separate denominator."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
A = D / "architecture/generated/successor_ARCH-C-0008/adjudication"
PY = sys.executable
ck = []


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def run(script):
    return subprocess.run([PY, str(A / script)], capture_output=True, text=True, cwd=str(A))


# artifacts parse
corr = json.loads((A / "interface_semantics_adjudication_corrected.json").read_text())
reg = json.loads((A / "new_findings_register.json").read_text())
ck.append(("corrected artifact parses", True))
ck.append(("new-findings register parses", True))
ck.append(("register tally P0=2 HIGH=5 MEDIUM=3", reg["tally"] == {"P0": 2, "HIGH": 5, "MEDIUM": 3}))
ck.append(("10 finding classes", len(reg["findings"]) == 10))
ck.append(("separate denominator declared", "NOT part of the 24" in reg["schema_note"] or "SEPARATE" in reg["schema_note"]))

# validator reproduces (83 line items, high+medium)
r = run("graph_endpoint_validator.py")
ck.append(("validator runs", r.returncode == 0))
vf = json.loads((A / "validator_findings.json").read_text())
ck.append(("validator 70 edges", vf["edges"] == 70))
ck.append(("validator severity totals present", "high" in vf["severity_totals"]))

# mutations 8/8
r = run("test_validator_mutations.py")
ck.append(("mutations 8/8", r.returncode == 0 and "8/8" in r.stdout))

# ARCH-C-0008 immutable
r = subprocess.run([PY, str(ROOT / ".claude/scripts/architecture_candidate.py"),
                    "--root", str(ROOT), "--design", "gpgpu_chiplets",
                    "verify-integrity", "--candidate-id", "ARCH-C-0008"],
                   capture_output=True, text=True)
ck.append(("ARCH-C-0008 immutable digest_match", r.returncode == 0 and '"digest_match": true' in r.stdout))

# canonical untouched
ck.append(("canonical mas.json unchanged",
           sha(D / "mas/mas.json") == "fa77ab3aa8878954ccf5555cbe09ec12df20446d7984e4ab7da6dbd676492e7c"))
ck.append(("canonical PRD.md unchanged",
           sha(D / "PRD.md") == "4739ad76cdb49c52d6a515e11146c5d952d0b0b78bac9f0e170b446a870f2392"))

# no successor candidate created
cand_dirs = sorted(p.name for p in (D / "architecture/candidates").glob("ARCH-C-*"))
ck.append(("no ARCH-C-0009 successor created", "ARCH-C-0009" not in cand_dirs))

# firewall upgraded to P0
fw = next(x for x in corr["corrected_decision_matrix"] if "firewall" in x["item"])
ck.append(("firewall verdict = P0_BLOCKING", fw["verdict"] == "P0_BLOCKING"))
# M03 acks withdrawn
ck.append(("M03 acks WITHDRAWN", corr["re_adjudication_M03"]["withdraw_c8_acks"]["verdict"].startswith("WITHDRAWN")))
# audit deferred
ck.append(("audit_log EVIDENCE_DEFERRED", corr["audit_log_verdict"]["verdict"].startswith("EVIDENCE_DEFERRED")))

passed = sum(1 for _n, ok in ck if ok)
for n, ok in ck:
    print(f"  [{'PASS' if ok else 'FAIL'}] {n}")
print(f"\n{passed}/{len(ck)} correction-round gate checks PASS")
print("corrected artifact sha256:", sha(A / "interface_semantics_adjudication_corrected.json"))
print("new-findings register sha256:", sha(A / "new_findings_register.json"))
print("candidate dirs:", cand_dirs)
sys.exit(0 if passed == len(ck) else 1)
