#!/usr/bin/env python3
"""Phase-0.5 normalization: correct ONLY phase0_routing.json metadata so the semantic
denominator reads as 24 Contract-gap findings (23 ordinary architecture-gate entries + the
CBB-002 entry, which stays CBB read-only for IMPLEMENTATION but still requires architecture
adjudication). Derived from the sealed audit + register — the sealed audit and product RTL are
untouched. Re-anchors to the recomputed audit/register hashes.
"""
import json, hashlib, datetime

BASE = "/home/s8/Babel/designs/gpgpu_chiplets/rtl/reports/audits/RTL-C-0027"
AUDIT = f"{BASE}/architecture-defect-audit.md"
REG = f"{BASE}/closure_register.json"
ROUTING = f"{BASE}/phase0_routing.json"
EXPECT_AUDIT = "bfe795b7d459877564ede62989987f8fea134a332a52bf0ce8dbddfdde27b77c"
EXPECT_REG = "3d35c5db52346512f52cf34f41a8a1bd4b27a56110ae0b4544c67e4c2de8c3b6"

audit_sha = hashlib.sha256(open(AUDIT, "rb").read()).hexdigest()
reg_sha = hashlib.sha256(open(REG, "rb").read()).hexdigest()
assert audit_sha == EXPECT_AUDIT, f"AUDIT DRIFT {audit_sha}"
assert reg_sha == EXPECT_REG, f"REGISTER DRIFT {reg_sha}"

reg = json.load(open(REG))
cg = [f for f in reg["findings"] if f["status"] == "Contract gap"]
assert len(cg) == 24, f"expected 24 Contract-gap, got {len(cg)}"
cbb = [f for f in cg if f["id"] == "RTLDEF-CBB-002"]
assert len(cbb) == 1, "RTLDEF-CBB-002 must be exactly one Contract-gap entry"
ordinary = [f for f in cg if f["id"] != "RTLDEF-CBB-002"]
assert len(ordinary) == 23

d = json.load(open(ROUTING))

# --- correction: reconcile the semantic denominator as 24 ---
d["audit_sha256_recomputed"] = audit_sha
d["register_sha256_recomputed"] = reg_sha
d["phase0_5_normalization"] = {
    "applied_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "note": "Semantic denominator reconciled to 24 Contract-gap findings (was split 23 arch-gate + CBB-002 under a separate CBB bucket). CBB-002 stays CBB read-only-reuse for IMPLEMENTATION but requires architecture adjudication like the other 23, so it belongs in the Phase-1 semantic denominator.",
    "semantic_denominator": 24,
    "ordinary_architecture_gate": 23,
    "cbb_read_only_but_arch_adjudicated": ["RTLDEF-CBB-002"],
    "named_p0_contract_gap": sorted([f["id"] for f in cg if f["severity"] == "P0"]),
}

# rewrite the route bucket so ARCH-USER-GATE = 24 (incl CBB-002), and the CBB bucket no longer
# double-counts CBB-002 as a non-adjudicated item. CBB read-only bucket drops to 3.
rb = d["route_buckets_active"]
cg_p0 = sum(1 for f in cg if f["severity"] == "P0")
rb["ARCH-USER-GATE (semantic decision needed / Contract gap)"] = {
    "count": 24, "p0": cg_p0,
    "note": "24 = 23 ordinary + RTLDEF-CBB-002 (CBB read-only for implementation, arch-adjudicated for semantics)",
}
# CBB read-only-reuse bucket: the 4 CBB findings minus CBB-002 (now counted in arch-gate) = 3.
rb["CBB read-only-reuse (instantiate-only)"] = {
    "count": 3, "p0": 0,
    "note": "CBB-001/003/004; CBB-002 is Contract-gap and counted in the ARCH-USER-GATE denominator (still read-only for implementation).",
}

d["next_legal_phase"] = (
    "PHASE 1 - ARCHITECTURE DECISIONS: adjudicate all 24 Contract-gap findings "
    "(8 P0: RTLDEF-M01-011, M03-007, M08-002, M08-004, M09-004, M10-007, M12-005, M14-002) + "
    "produce a normative M01 port/connection map + boot/epoch/envelope/AXI-TL/lifecycle/HIPI-DRAM-DFT "
    "semantics. CBB-002 adjudicated as read-only-for-implementation."
)

with open(ROUTING, "w") as fh:
    json.dump(d, fh, indent=2, ensure_ascii=False)
new_sha = hashlib.sha256(open(ROUTING, "rb").read()).hexdigest()
print(f"phase0_routing.json normalized. denominator=24 (23 ordinary + CBB-002).")
print(f"  ARCH-USER-GATE bucket: 24 / P0 {cg_p0}")
print(f"  CBB read-only bucket: 3")
print(f"  new phase0_routing.json sha256={new_sha}")
