#!/usr/bin/env python3
"""Phase-0 deterministic register builder for RTL-C-0027 closure program.

Parses the sealed architecture-defect-audit.md finding tables into a
machine-readable register. This is EVIDENCE (candidate-scoped, non-authoritative);
it does not fabricate verdicts — every row is derived from the audit table cells
plus the sealed ownership manifest and the §11 dependency graph.
"""
import json, re, hashlib, sys, datetime

ROOT = "/home/s8/Babel/designs/gpgpu_chiplets"
AUDIT = f"{ROOT}/rtl/reports/audits/RTL-C-0027/architecture-defect-audit.md"
EXPECT_AUDIT_SHA = "bfe795b7d459877564ede62989987f8fea134a332a52bf0ce8dbddfdde27b77c"

# --- integrity: bind to the exact audit snapshot ---
raw = open(AUDIT, "rb").read()
sha = hashlib.sha256(raw).hexdigest()
if sha != EXPECT_AUDIT_SHA:
    sys.exit(f"AUDIT_DRIFT expected={EXPECT_AUDIT_SHA} got={sha}")

text = raw.decode("utf-8")
lines = text.splitlines()

# --- module -> (file path, owner permission, write_set) ---
# from rtl_ownership_manifest.json path globs
MOD_FILE = {
    "M01": "rtl/top/gpgpu_chiplet_top.sv",
    "M02": "rtl/ctrl/clock_reset_manager.sv",
    "M03": "rtl/ctrl/local_system_controller.sv",
    "M04": "rtl/ctrl/security_policy_agent.sv",
    "M05": "rtl/ctrl/system_csr.sv",
    "M06": "rtl/ctrl/ctrl_ingress_mux.sv",
    "M07": "rtl/ctrl/axil_ctrl_fabric_1m2s.sv",
    "M08": "rtl/ctrl/gpgpu_subsystem_wrapper.sv",
    "M09": "rtl/ctrl/gpgpu_mem_cdc_bridge.sv",
    "M10": "rtl/io/axi_mem_fabric_2m1s.sv",
    "M11": "rtl/io/hipi_endpoint.sv",
    "M12": "rtl/io/hipi_mem_cdc_bridge.sv",
    "M13": "rtl/ctrl/hipi_ctrl_cdc_bridge.sv",
    "M14": "rtl/dram/dram_stack_controller.sv",
    "M15": "rtl/dram/dram_stack_blackbox.sv",
    "M16": "rtl/mgmt/jtag_tap_debug_gateway.sv",
    "M17": "rtl/dft/dft_scan_mbist_controller.sv",
    "M18": "rtl/dft/multidie_stack_test_wrapper.sv",
    "CBB": "cbb/rtl/gpgpu_chiplets_cbb.sv",
    "VGPU": "rtl/gpgpu/** (frozen)",
    "VER": "(verification/evidence-ledger; not product RTL)",
}
# permission per manifest globs
def owner_perm(path):
    if path.startswith("rtl/gpgpu/"):
        return "read-only-exact-digest (FROZEN)"
    if path.startswith("cbb/"):
        return "read-only-reuse"
    if path.startswith("rtl/dram/"):
        return "authorized-write"
    if path.startswith("rtl/ctrl/") or path.startswith("rtl/io/") \
       or path.startswith("rtl/top/") or path.startswith("rtl/mgmt/") \
       or path.startswith("rtl/dft/"):
        return "scoped-write"
    return "n/a (evidence/harness)"

# module -> work package (from §11.2 + dependency graph §11.3)
MOD_WP = {
    "M01": "WP-RTL-M01-CONNECTIVITY",
    "M02": "WP-RTL-BOOT", "M03": "WP-RTL-BOOT",
    "M04": "WP-RTL-BOOT",  # policy-ready is a boot milestone; sec negatives also WP-SEC-DFT
    "M05": "WP-RTL-AXIL", "M06": "WP-RTL-AXIL", "M07": "WP-RTL-AXIL",
    "M08": "WP-RTL-AXI-MEM", "M09": "WP-RTL-AXI-MEM", "M10": "WP-RTL-AXI-MEM",
    "M11": "WP-RTL-HIPI-PARTIAL",
    "M12": "WP-RTL-RAS-CDC", "M13": "WP-RTL-AXIL",
    "M14": "WP-RTL-DRAM-MODEL", "M15": "WP-RTL-DRAM-MODEL",
    "M16": "WP-RTL-SEC-DFT", "M17": "WP-RTL-SEC-DFT", "M18": "WP-RTL-SEC-DFT",
    "CBB": "WP-RTL-RAS-CDC",
    "VGPU": "WP-RTL-EVIDENCE-FREEZE",
    "VER": "WP-RTL-EVIDENCE-FREEZE",
}
# status -> route (adjudication rules from the prompt)
STATUS_ROUTE = {
    "Confirmed": "confirmed:reproduce-then-edit-in-owner-scope",
    "Contract gap": "architecture-user-gate:no-invented-semantics",
    "Potential": "potential:focused-dynamic-or-formal-before-classify",
    "Evidence gap": "evidence-gap:retain-fail-closed-no-guess",
    "Closed": "closed:retain-historical-regression-protection",
}
# WP dependency edges from §11.3
WP_DEPENDS = {
    "WP-RTL-EVIDENCE-FREEZE": [],
    "WP-RTL-BOOT": ["WP-RTL-EVIDENCE-FREEZE"],
    "WP-RTL-M01-CONNECTIVITY": ["WP-RTL-EVIDENCE-FREEZE"],
    "WP-RTL-AXIL": ["WP-RTL-BOOT", "WP-RTL-M01-CONNECTIVITY"],
    "WP-RTL-AXI-MEM": ["WP-RTL-BOOT", "WP-RTL-M01-CONNECTIVITY"],
    "WP-RTL-DRAM-MODEL": ["WP-RTL-AXI-MEM"],
    "WP-RTL-RAS-CDC": ["WP-RTL-M01-CONNECTIVITY", "WP-RTL-AXIL", "WP-RTL-AXI-MEM"],
    "WP-RTL-HIPI-PARTIAL": ["WP-RTL-BOOT"],
    "WP-RTL-SEC-DFT": ["WP-RTL-M01-CONNECTIVITY"],
    "WP-RTL-SYSTEM-VERIF": ["WP-RTL-AXIL", "WP-RTL-DRAM-MODEL",
                            "WP-RTL-RAS-CDC", "WP-RTL-HIPI-PARTIAL", "WP-RTL-SEC-DFT"],
}

# --- parse finding rows: | `RTLDEF-...` | Sev / Status | evidence | closure | ---
row_re = re.compile(r"^\|\s*`(RTLDEF-[A-Z0-9]+-\d+)`\s*\|(.+?)\|(.+?)\|(.+?)\|\s*$")
sev_re = re.compile(r"(P[0-3])\s*/\s*\*{0,2}([A-Za-z ]+?)\*{0,2}\s*(?:\(C27\))?\s*$")

findings = []
for ln in lines:
    m = row_re.match(ln)
    if not m:
        continue
    fid, sevcell, evid, closure = (x.strip() for x in m.groups())
    sm = sev_re.search(sevcell.replace("**", "").strip())
    if not sm:
        # e.g. "P0 / **Closed (C27)**"
        sm = re.search(r"(P[0-3])\s*/\s*(.+)", sevcell.replace("**", "").strip())
        sev = sm.group(1)
        status = sm.group(2).replace("(C27)", "").strip()
    else:
        sev, status = sm.group(1), sm.group(2).strip()
    status = status.replace("(C27)", "").strip()
    mod = fid.split("-")[1]
    path = MOD_FILE.get(mod, "unknown")
    wp = MOD_WP.get(mod, "WP-RTL-SYSTEM-VERIF")
    findings.append({
        "id": fid,
        "module": mod,
        "severity": sev,
        "status": status,
        "owner_role": "bba-rtl-coder" if owner_perm(path).endswith("write")
                      or "scoped" in owner_perm(path) or "authorized" in owner_perm(path)
                      else ("verification/harness" if mod == "VER" else "upstream-frozen/reuse"),
        "write_set": path,
        "write_permission": owner_perm(path),
        "work_package": wp,
        "wp_depends_on": WP_DEPENDS.get(wp, []),
        "route": STATUS_ROUTE.get(status, f"UNMAPPED_STATUS:{status}"),
        "authority": "MAS/module+system contracts (target) vs C27 sealed bytes (impl); "
                     "ARCH-R-0004 is verification_seed_successor only (no RTL semantic authority)",
        "source_evidence": evid,
        "closure_predicate": closure,
        "reproduction": "audit-cell + candidate-local Verilator/WP-SYS evidence; "
                        "Confirmed=static-provable, Potential=needs-dynamic/formal, "
                        "Evidence gap=needs-external-input",
    })

# --- tallies ---
active = [f for f in findings if f["status"] != "Closed"]
closed = [f for f in findings if f["status"] == "Closed"]
by_sev = {}
by_status = {}
by_wp = {}
for f in active:
    by_sev[f["severity"]] = by_sev.get(f["severity"], 0) + 1
    by_status[f["status"]] = by_status.get(f["status"], 0) + 1
    by_wp[f["work_package"]] = by_wp.get(f["work_package"], 0) + 1

register = {
    "schema_note": "Phase-0 closure register — candidate-scoped EVIDENCE, non-authoritative. "
                   "Derived deterministically from the sealed audit tables; no verdict fabricated.",
    "design": "gpgpu_chiplets",
    "rtl_candidate_id": "RTL-C-0027",
    "candidate_digest": "d-f83a3cec669e693a9784e74f",
    "candidate_immutable": True,
    "mas_set_id": "mas-fa77ab3aa8878954ccf5555c",
    "architecture_binding": "ARCH-R-0004 (verification_seed_successor; no RTL semantic authority)",
    "audit_source": "rtl/reports/audits/RTL-C-0027/architecture-defect-audit.md",
    "audit_sha256": sha,
    "built_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "tallies": {
        "total_historical": len(findings),
        "active": len(active),
        "closed": len(closed),
        "by_severity_active": by_sev,
        "by_status_active": by_status,
        "by_work_package_active": dict(sorted(by_wp.items())),
    },
    "work_package_dependency_graph": WP_DEPENDS,
    "findings": findings,
}

out = f"{ROOT}/rtl/reports/audits/RTL-C-0027/closure_register.json"
with open(out, "w") as fh:
    json.dump(register, fh, indent=2, ensure_ascii=False, sort_keys=False)
print(f"parsed {len(findings)} findings -> {out}")
print(f"active={len(active)} closed={len(closed)}")
print(f"by_severity_active={by_sev}")
print(f"by_status_active={by_status}")
print(f"by_work_package_active={json.dumps(dict(sorted(by_wp.items())),ensure_ascii=False)}")
# self-hash the register for external evidence
rsha = hashlib.sha256(open(out,'rb').read()).hexdigest()
print(f"register_sha256={rsha}")
