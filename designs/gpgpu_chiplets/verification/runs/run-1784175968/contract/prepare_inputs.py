from __future__ import annotations
import json, re
from pathlib import Path
BASE = Path("/home/s8/Babel")
RUN = BASE / "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract"
diag = []

prof = {"schema_version": "1.0", "profile_id": "system-gpgpu-no-uvm", "methodology": "directed_sva_scoreboard_no_uvm", "primary_dynamic_backend": "verilator", "secondary_dynamic_backend": "xcelium", "coverage_targets": {"line": 90, "branch": 80, "toggle": 70}, "formal_policy": {"required": True, "must_prove_property_sets": ["R-AXI-CHANNEL", "R-CTRL-INGRESS", "R-CMD-ATOMIC", "R-HIPI-REPLAY", "R-SRC-ID-REMAP", "R-EXACTLY-ONCE"]}, "coverage_scope": {"denominator_exclusions": ["EXC-FROZEN-GPGPU-CORE"]}, "waiver_policy": {"allow_external_ledger": True, "self_authorization_forbidden": True}, "required_evidence": ["coverage_db", "formal_report", "requirement_closure"]}
try:
    import yaml
    with open(BASE / ".claude/references/verification/profiles/system-gpgpu-no-uvm.yaml") as _f:
        prof = yaml.safe_load(_f)
except (ImportError, Exception): pass
(RUN / "profile.json").write_text(json.dumps(prof, indent=2))
print("[OK] profile.json")
