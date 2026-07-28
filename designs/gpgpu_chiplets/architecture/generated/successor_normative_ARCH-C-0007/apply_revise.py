#!/usr/bin/env python3
"""Deterministic materialization of the 5 Phase-1 REVISE decisions onto the staged ARCH-C-0002
contract set. Edits ONLY the worker-authorable staged contracts under
architecture/generated/successor_normative_ARCH-C-0007/contract/. Canonical designs/<d>/mas/mas.json
is NOT touched (release-promotion-only; regenerated via promote projection at the user-gated step).

Decisions (phase1_adjudication.json sha 3da3eb54...):
  M01-004  REVISE  add M01 lifecycle_strap top input (POR-latched) + M04->M01 connection
  M02-005  REVISE  reconcile epoch wording to cold-POR-only (m02 contract + clock_reset_contract)
  M03-005  REVISE  add *_ack input ports + scoped-reset scope + level-until-accepted semantics
  M04-005A REVISE  wire sysdbg_access_grant -> M06 (existing consumer only)
  M04-005B+ ARCH_DECISION_REQUIRED (fail-closed; NO consumer port creation) -- recorded, not wired
  CBB-002  REVISE  add cbb_library node to module_tree + authority_registry entry
"""
import json
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/generated/successor_normative_ARCH-C-0007/contract")
LOG = {"decisions": {}, "edited_files": []}


def load(rel):
    return json.loads((C / rel).read_text())


def save(rel, obj):
    (C / rel).write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n")
    LOG["edited_files"].append(rel)


# ── M01-004: add lifecycle_strap top input port (POR-latched) ──
m01 = load("modules/mgmt/m01_gpgpu_chiplet_top.json")
names = [p["name"] for p in m01["ports"] if isinstance(p, dict)]
if "lifecycle_strap" not in names:
    # insert after por_n to keep clocks/reset/strap grouped
    strap = {
        "name": "lifecycle_strap", "direction": "input", "width": 2, "domain": "async_aon",
        "protocol": "por_latched_strap",
        "note": "M01-004 REVISE: POR-latched lifecycle strap (TEST/DEV/LOCKED). Sourced from an "
                "always-on / POR domain, sampled at por_n deassert, sticky thereafter; drives M04 "
                "lifecycle_strap. Default-deny holds until lifecycle_valid."
    }
    idx = next((i for i, p in enumerate(m01["ports"]) if isinstance(p, dict) and p["name"] == "por_n"), len(m01["ports"]) - 1)
    m01["ports"].insert(idx + 1, strap)
    m01.setdefault("binding_decisions", []).append(
        "M01-004: lifecycle_strap[1:0] is a top-level POR-latched input (17th port); source is the "
        "AON/POR strap; connects to M04.lifecycle_strap (CONN-069).")
save("modules/mgmt/m01_gpgpu_chiplet_top.json", m01)
LOG["decisions"]["M01-004"] = {"class": "REVISE", "status": "MATERIALIZED",
    "change": "added lifecycle_strap[1:0] top input (17 ports total) + binding_decision"}

# ── M04-005A + M01-004 connection: connection_graph edges ──
cg = load("integration/connection_graph.json")
existing = {c["connection_id"] for c in cg["connections"]}
def add_conn(cid, sm, sp, dm, dp, proto, width, crossing, note):
    if cid in existing:
        return
    cg["connections"].append({
        "connection_id": cid, "source_module": sm, "source_port": sp,
        "dest_module": dm, "dest_port": dp, "protocol": proto, "width": width,
        "domain_crossing": crossing, "note": note})
    existing.add(cid)

# M01-004: strap source -> M04 (the strap enters at M01 top and fans to M04)
add_conn("CONN-069", "M01", "lifecycle_strap", "M04", "lifecycle_strap",
         "por_latched_strap", 2, "none (async_aon; sampled at POR)",
         "M01-004 REVISE: top-level POR-latched lifecycle strap drives M04 policy agent.")
# M04-005A: sysdbg_access_grant -> M06 (existing consumer input port)
add_conn("CONN-070", "M04", "sysdbg_access_grant", "M06", "sysdbg_access_grant",
         "gate", 1, "none (clk_sys)",
         "M04-005A REVISE: authority-complete enforcement edge (M06 declares the consumer input).")
cg["total_connections"] = len(cg["connections"])
save("integration/connection_graph.json", cg)
LOG["decisions"]["M04-005A"] = {"class": "REVISE", "status": "MATERIALIZED",
    "change": "CONN-070 sysdbg_access_grant->M06 (sole authority-complete enforcement edge)"}
LOG["decisions"]["M04-005B+"] = {"class": "ARCH_DECISION_REQUIRED", "status": "REVISE_OPEN",
    "fail_closed": True, "no_port_creation": True,
    "proposed_consumers_NON_AUTHORITATIVE": {
        "firewall_aperture_enable[6]": "candidate: M10 axi_mem_fabric decode (NO input port today)",
        "dft_enable": "candidate: M16/M17 (declare ZERO input ports today)",
        "audit_log_valid/data": "candidate: M05 CSR audit page (NO audit input today)",
        "jtag_bus_grant": "candidate: M16 TAP (NO input port today)"},
    "note": "Producer width alone is insufficient authority for consumer semantics/reset/handshake/"
            "enforcement-point/failure-response. Requires a dedicated interface-semantics adjudication. "
            "Capabilities remain FAIL-CLOSED: no claim of firewall/DFT/audit/JTAG enforcement."}

# ── M02-005: reconcile epoch wording to COLD-POR-ONLY (detailed MAS is authoritative) ──
m02 = load("modules/mgmt/m02_clock_reset_manager.json")
COLD = ("Monotonic 16-bit system reset epoch, broadcast to 14 consumers; increments ONLY on "
        "cold POR-aligned reset-domain init and wraps only on cold POR (M02-005 REVISE, reconciled "
        "to detailed MAS M02 MAS.md §7). Warm/fault per-domain resets do NOT bump the system "
        "epoch; stale-completion across a warm/fault reset is handled by bridge-local per-domain "
        "reset_epoch tags + drain, not by this counter.")
COLD_TX = ("16-bit system epoch broadcast to all 14 consumers, held level; advances once per cold "
           "POR-aligned reset-domain init only (M02-005 REVISE). Not advanced on warm/fault "
           "per-domain reset (bridge-local generation covers those).")
changed = 0
for cnt in m02.get("counters", []):
    if isinstance(cnt, dict) and "reset release cycle" in str(cnt.get("description", "")):
        cnt["description"] = COLD; changed += 1
for tx in m02.get("transactions", []):
    if isinstance(tx, dict) and "reset cycle completion" in str(tx.get("description", "")):
        tx["description"] = COLD_TX; changed += 1
save("modules/mgmt/m02_clock_reset_manager.json", m02)
LOG["decisions"]["M02-005"] = {"class": "REVISE", "status": "MATERIALIZED",
    "change": f"reconciled {changed} M02 epoch descriptions to cold-POR-only; bridge-local warm/fault",
    "mas_json_note": "canonical mas/mas.json (lines 502/518) NOT edited (release-promotion-only); "
                     "regenerates via promote projection at the user-gated step (deferred)."}

# clock_reset_contract: reaffirm cold-POR-only + bridge-local (add an explicit binding note; the
# reset_epoch tag wording there is already bridge-local-compatible, so we ADD not overwrite).
crc = load("system/clock_reset_contract.json")
crc.setdefault("binding_notes", []).append(
    "M02-005 REVISE: the SYSTEM reset epoch (M02 current_epoch) advances ONLY on cold POR-aligned "
    "reset-domain init; warm/fault per-domain resets use bridge-local per-domain reset_epoch tags "
    "(already specified) for stale-completion detection and do NOT bump the system epoch.")
save("system/clock_reset_contract.json", crc)

# ── M03-005: add *_ack input ports + scoped-reset scope + level-until-accepted semantics ──
m03 = load("modules/mgmt/m03_local_system_controller.json")
mnames = [p["name"] for p in m03["ports"] if isinstance(p, dict)]
ACKS = [
    ("dram_init_ack", "M03-005 REVISE: level ack for dram_init_req; req held level-until-accepted; "
                      "completion = ack observed while req high, then req deasserts."),
    ("hipi_retrain_ack", "M03-005 REVISE: level ack for hipi_retrain_req; level-until-accepted."),
    ("gpgpu_scoped_reset_ack", "M03-005 REVISE: level ack for gpgpu_scoped_reset_req; "
                      "level-until-accepted; completion on ack."),
]
# insert each ack right after its matching req
for ack_name, note in ACKS:
    if ack_name in mnames:
        continue
    req_name = ack_name.replace("_ack", "_req")
    req_idx = next((i for i, p in enumerate(m03["ports"])
                    if isinstance(p, dict) and p.get("name") == req_name), None)
    ack_port = {"name": ack_name, "direction": "input", "width": 1, "domain": "clk_sys",
                "protocol": "handshake", "note": note}
    if req_idx is not None:
        m03["ports"].insert(req_idx + 1, ack_port)
    else:
        m03["ports"].append(ack_port)
# also upgrade the three req ports' notes to state level-until-accepted + scope
SCOPE = {
    "dram_init_req": "req held level until dram_init_ack; targets the DRAM init/bring-up sequencer.",
    "hipi_retrain_req": "req held level until hipi_retrain_ack; targets the HIPI link retrain FSM.",
    "gpgpu_scoped_reset_req": "req held level until gpgpu_scoped_reset_ack; SCOPED-RESET TARGET = "
        "{M08 gpgpu wrapper + GPU core + M09 gpgpu-side epoch}, NOT the system reset tree; "
        "completion on ack; re-entrant.",
}
for p in m03["ports"]:
    if isinstance(p, dict) and p.get("name") in SCOPE:
        p["note"] = "M03-005 REVISE: " + SCOPE[p["name"]]
m03.setdefault("binding_decisions", []).append(
    "M03-005: dram_init/hipi_retrain/gpgpu_scoped_reset are level-until-accepted req/ack pairs; "
    "gpgpu_scoped_reset scope = M08 wrapper + GPU core + M09 gpgpu-side epoch (not the system tree).")
save("modules/mgmt/m03_local_system_controller.json", m03)
LOG["decisions"]["M03-005"] = {"class": "REVISE", "status": "MATERIALIZED",
    "change": "added 3 *_ack input ports + level-until-accepted + scoped-reset target scope"}

# M03-005 connections: the M03-side ack INPUT ports are added above. Wiring them requires the
# TARGET modules (M14/M08/M11) to expose ack OUTPUT ports, which their sealed contracts do NOT
# declare. Per the same discipline as M04-005B (do not invent producer interface beyond authority),
# we DO NOT add CONN-071/072/073 here — the producer-side ack outputs are a named downstream
# obligation for a module-contract interface addition on M14/M08/M11.
LOG["decisions"]["M03-005"]["producer_ack_outputs_OBLIGATION"] = {
    "status": "ARCH_DECISION_REQUIRED / interface-addition",
    "missing_producer_ports": {
        "M14.dram_init_ack": "DRAM controller must expose a dram_init completion ack output",
        "M08.gpgpu_scoped_reset_ack": "gpgpu wrapper must expose a scoped-reset completion ack output",
        "M11.hipi_retrain_ack": "HIPI endpoint must expose a retrain completion ack output"},
    "note": "M03-005 materialized the M03-side ack inputs + level-until-accepted + scoped-reset "
            "scope (the adjudicated M03 change). Producer-side ack outputs on M14/M08/M11 are a "
            "downstream module-interface addition, not invented here (fail-closed)."}

# ── CBB-002: add cbb_library node to module_tree + authority_registry entry ──
mt = load("integration/module_tree.json")
mt_ids = [m["module_id"] for m in mt["modules"] if isinstance(m, dict)]
if "CBB-LIB" not in mt_ids:
    mt["modules"].append({
        "module_id": "CBB-LIB", "module_name": "gpgpu_chiplets_cbb", "parent": "M01",
        "children": [], "domain": "multi", "role": "reusable CDC/sync primitive library "
        "(cbb_async_fifo_gray, cbb_req_ack_sync, cbb_sync_2ff, ...); instantiate-only, read-only RTL",
        "package_id": "wp-cbb-library",
        "note": "CBB-002 REVISE: unified CBB-library node. Catalog + compile-order + shared "
                "CDC constraints/waivers + formal ownership are governed by the cbb_library authority. "
                "CBB RTL remains read-only-reuse (no per-module private FIFO/mailbox)."})
    # do NOT add CBB-LIB to M01.children (it is a library, not an instantiated child in the DAG);
    # recorded as parent=M01 for tree attachment only.
    mt["total_modules"] = len(mt["modules"])
save("integration/module_tree.json", mt)

ar = load("integration/authority_registry.json")
ar_keys = [e["authority_key"] for e in ar["entries"]]
if "cbb_library" not in ar_keys:
    ar["entries"].append({
        "authority_key": "cbb_library",
        "owner_package": "wp-cbb-library",
        "fact_class": "cbb_catalog_and_governance",
        "source_file": "designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv",
        "governs": ["catalog", "compile_order", "shared_cdc_constraints", "shared_waivers",
                    "formal_ownership"],
        "note": "CBB-002 REVISE: single authority for the CBB catalog + compile order + shared "
                "CDC constraints/waivers + formal ownership. Implementation is read-only-reuse "
                "(instantiate-only); closes the M12-001 private-FIFO governance gap."})
    ar["entry_count"] = len(ar["entries"])
save("integration/authority_registry.json", ar)
LOG["decisions"]["CBB-002"] = {"class": "REVISE", "status": "MATERIALIZED",
    "change": "added CBB-LIB module_tree node + cbb_library authority_registry entry (read-only-reuse)"}

# ── carried non-REVISE decisions ──
LOG["carried"] = {
    "INTERPRET_binding_clarifications": {
        "RTLDEF-M05-003": "reserved bits = RAZ/WI; unmapped offsets = DECERR (contract already says so).",
        "RTLDEF-M06-005": "AXI has no timeout; single-outstanding + quiescent handover is contract-mandated (no early-abort)."},
    "RTL_FIX_downstream_manifest_count": 16,
    "EVIDENCE_DEFERRED": {"RTLDEF-M05-004": "fail-closed: needs sealed RDL + machine equivalence tool."}}

print("all contract edits applied.")
for k in ("M01-004", "M02-005", "M03-005", "M04-005A", "M04-005B+", "CBB-002"):
    print(f"  {k}: {LOG['decisions'][k]['status']}")
print("edited files:", sorted(set(LOG["edited_files"])))
(C.parent / "_apply_log.json").write_text(json.dumps(LOG, indent=2, ensure_ascii=False))
