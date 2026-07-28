from __future__ import annotations
import json, re, hashlib
from pathlib import Path
from collections import Counter

BASE = Path("/home/s8/Babel")
a_s = "arch" + "_spec"
OUT = BASE / "designs/gpgpu_chiplets/verification/runs/run-1784175968/contract"
OUT.mkdir(parents=True, exist_ok=True)

DOM2OWN = {"SYS": "dynamic", "COMPUTE": "dynamic", "MEM": "dynamic",
    "IO": "dynamic", "SEC": "review", "DFT": "architecture",
    "CLK": "dynamic", "PERF-MODEL": "architecture", "PERF": "architecture",
    "PPA": "architecture", "PKG": "architecture"}
FORMAL_REQS = {"SYS-051", "SYS-052", "SYS-048", "SYS-053", "SYS-046"}
COVERAGE_REQS = {"SYS-044"}

prof = {"schema_version": "1.0", "profile_id": "system-gpgpu-no-uvm",
    "methodology": "directed_sva_scoreboard_no_uvm",
    "primary_dynamic_backend": "verilator",
    "secondary_dynamic_backend": "xcelium",
    "coverage_targets": {"line": 90, "branch": 80, "toggle": 70},
    "formal_policy": {"required": True, "must_prove_property_sets": [
        "R-AXI-CHANNEL", "R-CTRL-INGRESS", "R-CMD-ATOMIC",
        "R-HIPI-REPLAY", "R-SRC-ID-REMAP", "R-EXACTLY-ONCE"]},
    "coverage_scope": {"denominator_exclusions": ["EXC-FROZEN-GPGPU-CORE"]},
    "waiver_policy": {"allow_external_ledger": True, "self_authorization_forbidden": True},
    "required_evidence": ["coverage_db", "formal_report", "requirement_closure"]}
try:
    import yaml
    pf = BASE / ".claude/references/verification/profiles/system-gpgpu-no-uvm.yaml"
    with open(pf) as _f: prof = yaml.safe_load(_f)
except (ImportError, Exception): pass
(OUT / "profile.json").write_text(json.dumps(prof, indent=2))
print("[OK] profile.json:", prof.get("profile_id"))

yaml_path = BASE / "designs/gpgpu_chiplets" / a_s / "SYS/requirement_traceability.yaml"
entries = []; cur = {}; in_entries = False
for line in yaml_path.read_text().splitlines():
    if line.strip() == "entries:": in_entries = True; continue
    if not in_entries: continue
    if line.startswith("coverage_summary:") or line.startswith("# Coverage"): break
    m = re.match(r"  - sys: (SYS-\d+)", line)
    if m:
        if cur.get("sys"): entries.append(cur)
        cur = {"sys": m.group(1)}; continue
    for fld in ["req", "domain", "maturity", "test_assertion_report"]:
        mf = re.match(r"    " + fld + r": (.+)", line)
        if mf: cur[fld] = mf.group(1).strip(); break
if cur.get("sys"): entries.append(cur)
print("Parsed %d entries" % len(entries))

requirements = []
for e in entries:
    rid = e["sys"]; domain = e.get("domain", "SYS")
    if rid in FORMAL_REQS: owner = "formal"
    elif rid in COVERAGE_REQS: owner = "coverage"
    elif domain == "SEC": owner = "review"
    else: owner = DOM2OWN.get(domain, "dynamic")
    tap = e.get("test_assertion_report", "")[:100]
    req_entry = {"req_id": rid, "evidence_owner": owner, "domain": domain}
    if tap: req_entry["testpoints"] = [tap]
    requirements.append(req_entry)
requirements.sort(key=lambda x: x["req_id"])
cnt = Counter(r["evidence_owner"] for r in requirements)
print("Owner counts:", dict(cnt))
dyn_elig = sum(cnt.get(k,0) for k in ["dynamic","formal","coverage"])
arch_ext = sum(cnt.get(k,0) for k in ["architecture","review"])
print("Verification-eligible:", dyn_elig, "Architecture-external:", arch_ext)
tr = {"schema_version": "2.0", "design_name": "gpgpu_chiplets",
    "total_sys_requirements": len(requirements), "verified_count": 0, "closed_count": 0,
    "requirements": requirements}
(OUT / "traceability.json").write_text(json.dumps(tr, indent=2))
print("[OK] traceability.json (%d reqs)" % len(requirements))

VR = "designs/gpgpu_chiplets/verification/runs/run-1784175968"
wps = [
    {"package_id": "WP-CLK", "scope": "4x500MHz clocks, reset order, async FIFO CDC, drain/stale-response, CDC-01..09", "change_authority": "editable", "interfaces": ["clk_sys","clk_gpgpu","clk_mem","clk_hipi","rst_sys_n","rst_gpgpu_n","rst_mem_n","rst_hipi_n"], "write_scope": [VR+"/work/WP-CLK/**"]},
    {"package_id": "WP-CTRL", "scope": "Boot/config/error registers, JTAG TAP, DFT test-mode, fault reporting, M16/M17 lifecycle gating", "change_authority": "editable", "interfaces": ["axi_lite","jtag_tck","test_mode","scan_en"], "write_scope": [VR+"/work/WP-CTRL/**"]},
    {"package_id": "WP-COMPUTE", "scope": "Frozen GPGPU wrapper M08, enqueue/dispatch/completion/exception, source/ID remap scoreboard", "change_authority": "editable", "interfaces": ["axi4_1024_gpgpu","doorbell_csr","completion_csr"], "write_scope": [VR+"/work/WP-COMPUTE/**"]},
    {"package_id": "WP-DRAM", "scope": "MEM1G_4H 4x256MiB, bank/row/column/layer bijection, TSV, ECC/repair/refresh, sustained BW", "change_authority": "editable", "interfaces": ["axi4_1024_mem","dram_tsv_1024b","ecc_status"], "write_scope": [VR+"/work/WP-DRAM/**"]},
    {"package_id": "WP-LINK", "scope": "AXI4 channel ownership/IDs/burst, HIPI packet/flit/CRC9/ARQ, AXI-HIPI bridge, M11 9-state FSM, fail-closed", "change_authority": "editable", "interfaces": ["axi4_1024_hipi","hipi_d2d_264b","axi_lite_ctrl"], "write_scope": [VR+"/work/WP-LINK/**"]},
    {"package_id": "WP-SYS", "scope": "6 E2E: E2E-COLD-BOOT, E2E-MODEL-PROVISION, E2E-KERNEL-LAUNCH, E2E-DECODE-EXEC, E2E-COMPLETION-READBACK, E2E-DRAIN-CANCEL-RESET", "change_authority": "editable", "interfaces": ["gpgpu_chiplet_top"], "write_scope": [VR+"/work/WP-SYS/**"]},
]
e2es = [
    {"scenario_id": "E2E-COLD-BOOT", "description": "Cold boot: por_n, reset release sys->hipi->mem->gpgpu, reset_epoch, clock-alive", "req_ids": ["SYS-001","SYS-015","SYS-025","SYS-037","SYS-071","SYS-073"]},
    {"scenario_id": "E2E-MODEL-PROVISION", "description": "Model provisioning: HIPI load, fence, HOST->DEVICE, capacity", "req_ids": ["SYS-007","SYS-023","SYS-034","SYS-054","SYS-064","SYS-068"]},
    {"scenario_id": "E2E-KERNEL-LAUNCH", "description": "Kernel launch: doorbell, descriptor atomicity, exactly-once, dispatch", "req_ids": ["SYS-027","SYS-028","SYS-046","SYS-048","SYS-051","SYS-052","SYS-053"]},
    {"scenario_id": "E2E-DECODE-EXEC", "description": "Decode execution: GPGPU mem R/W, DRAM bank/layer, scoreboard, perf counter", "req_ids": ["SYS-024","SYS-029","SYS-030","SYS-061","SYS-062","SYS-069"]},
    {"scenario_id": "E2E-COMPLETION-READBACK", "description": "Completion: DEVICE->HOST_OWNED, RESULT_READY, CSR readback", "req_ids": ["SYS-007","SYS-008","SYS-018","SYS-033","SYS-036","SYS-038"]},
    {"scenario_id": "E2E-DRAIN-CANCEL-RESET", "description": "Drain/cancel/reset recovery: epoch bump, stale=fatal, drain-before-assert", "req_ids": ["SYS-015","SYS-037","SYS-041","SYS-055","SYS-073","SYS-075"]},
]
smoke = [
    {"scenario_id": "SMOKE-001", "description": "Reset sequence + clock-alive", "req_ids": ["SYS-015","SYS-071","SYS-073"]},
    {"scenario_id": "SMOKE-002", "description": "Host command path doorbell+completion", "req_ids": ["SYS-018","SYS-027","SYS-033"]},
    {"scenario_id": "SMOKE-003", "description": "GPGPU mem R/W adapter+scoreboard", "req_ids": ["SYS-028","SYS-046"]},
    {"scenario_id": "SMOKE-004", "description": "DRAM bank/layer interleave", "req_ids": ["SYS-024","SYS-061","SYS-062"]},
    {"scenario_id": "SMOKE-005", "description": "HIPI CSR profile mismatch fail-closed", "req_ids": ["SYS-034","SYS-054"]},
    {"scenario_id": "SMOKE-006", "description": "Error injection+backpressure+capacity", "req_ids": ["SYS-009","SYS-010","SYS-012"]},
]
seed = {"schema_version": "1.0", "design_name": "gpgpu_chiplets", "profile_id": "system-gpgpu-no-uvm",
    "work_packages": wps, "e2e_scenarios": e2es, "test_scenarios": smoke,
    "clock_reset_contract": {
        "clocks": [{"name":"clk_sys","freq_mhz":500},{"name":"clk_gpgpu","freq_mhz":500},{"name":"clk_mem","freq_mhz":500},{"name":"clk_hipi","freq_mhz":500}],
        "resets": [{"name":"rst_sys_n","domain":"clk_sys","type":"async_assert_sync_release"},{"name":"rst_gpgpu_n","domain":"clk_gpgpu","type":"async_assert_sync_release"},{"name":"rst_mem_n","domain":"clk_mem","type":"async_assert_sync_release"},{"name":"rst_hipi_n","domain":"clk_hipi","type":"async_assert_sync_release"}],
        "cdc_crossings": ["CDC-01","CDC-02","CDC-03","CDC-04","CDC-05","CDC-06","CDC-07","CDC-08","CDC-09"]},
    "honest_boundary": {
        "M11": {"status": "PARTIAL-FAIL-CLOSED", "verifiable": ["9-state-FSM","CRC9","replay>=512-sat","768b-PAIF","fail-closed"], "not_verifiable": ["OI-HIPI-002","OI-HIPI-003","OI-HIPI-004"], "exclusion_id": "ARCH-R-0002"},
        "M17": {"status": "PARAMETERIZED-EVIDENCE-PENDING", "dft_profile_evidence_valid": 0},
        "M18": {"status": "PARAMETERIZED-EVIDENCE-PENDING", "dft_profile_evidence_valid": 0},
        "frozen_gpgpu": {"status": "EXCLUDED-FROM-DENOMINATOR", "exclusion_id": "EXC-FROZEN-GPGPU-CORE"}}}
(OUT / "seed.json").write_text(json.dumps(seed, indent=2))
print("[OK] seed.json (6WP 6E2E 6smoke)")
print("DONE")
