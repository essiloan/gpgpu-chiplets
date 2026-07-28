#!/usr/bin/env python3
"""Classify the validator's 83 raw findings into honest severity CLASSES by consequence, and emit
the new-findings register (separate denominator). Grading rationale is explicit per class."""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
vf = json.loads((HERE / "validator_findings.json").read_text())
by_code = {}
for f in vf["findings"]:
    by_code.setdefault(f["code"], []).append(f)

# Consequence-based classes. NOTE: the graph uses a documented bundle/status-alias modeling
# convention (ARCH-C-0007 G2 gate already excluded CONN-001..068 from port conservation for this
# exact reason). We do NOT inflate every alias into a P0; we grade by whether real hardware/authority
# is missing vs whether it is a naming/aliasing representation gap.
CLASSES = {
    "GAP-GRAPH-01-AXI-BUNDLE-ALIAS": {
        "severity": "MEDIUM", "kind": "modeling-convention",
        "codes": ["ALIAS_BACKED_SOURCE", "ALIAS_BACKED_DEST"],
        "rationale": "AXI/AXIL/DRAM bundle endpoints (CONN-001..012) name a bundle the module does "
                     "not declare as a port/alias, BUT the constituent scalar channels (15-66 each) "
                     "DO exist. Real interface hardware present; the defect is that the graph label "
                     "is not a declared bundle-alias. Fix = declare bundle aliases in each module "
                     "contract (or expand edges to scalar channels). Not a missing-hardware P0."},
    "GAP-GRAPH-02-FF-NETWORK-PORTSURFACE": {
        "severity": "HIGH", "kind": "port-surface-vs-graph",
        "codes": ["GHOST_DEST_PORT", "MISSING_SOURCE_PORT"],
        "filter": lambda f: "ff_leg" in f["edge"] or "first_fault_evt_payload_o" in f["edge"],
        "rationale": "First-fault fan-in: graph uses first_fault_evt_payload_o (uniform) + M01.ff_legN "
                     "sinks, but producers declare NAME VARIANTS (M08 first_fault_evt_payload w/o _o; "
                     "M14 first_fault_snapshot 128b + fault_irq; M06/M07/M10 declare NONE) and M01 "
                     "declares NO ff_legN inputs at all. The 168-bit first-fault network is "
                     "documented REAL/closed in MAS but the module PORT SURFACE does not back the "
                     "graph. HIGH: correctness-core RAS path is graph-only."},
    "GAP-GRAPH-03-STATUS-ALIAS-M03": {
        "severity": "HIGH", "kind": "port-surface-vs-graph",
        "codes": ["MISSING_SOURCE_PORT"],
        "filter": lambda f: any(t in f["edge"] for t in (
            "dram_init_valid", "dram_ras_fault", "hipi_link_state", "hipi_profile_match",
            "hipi_u0_ready", "gpgpu_wrapper_ready", "gpgpu_wg_done", "gpgpu_fault",
            "clk_qualified", "irq_pending")),
        "rationale": "M03 status inputs (CONN-015,060-068): the graph source names do not match "
                     "producer output names. Some have a real backing signal under another name "
                     "(dram_init_valid=M14.init_done; hipi_link_state=M11.link_state_o; "
                     "clk_qualified=M02.clk_*_qualified x4; irq_pending=M05.irq) — an ALIAS gap. "
                     "Others are genuinely ABSENT as producer outputs (M08.gpgpu_wrapper_ready, "
                     "M08.gpgpu_wg_done, M11.hipi_profile_match) — a MISSING-PORT gap. Must be "
                     "split per-signal (done in the adjudication matrix)."},
    "GAP-GRAPH-04-EPOCH-SINK-ABSENT": {
        "severity": "HIGH", "kind": "ghost-sink-port",
        "codes": ["GHOST_EPOCH_DEST"],
        "rationale": "epoch_broadcast (CONN-034..047, 14 edges) targets epoch_in on 14 modules; "
                     "10 (M03/M04/M05/M06/M07/M08/M10/M14/M16/M18) declare NO epoch input port at "
                     "all; M09 has epoch_reset (semantically different), M11/M12/M13 have "
                     "event_epoch_i (name variant). M02's own obligation says 'exactly 14 consumers "
                     "except M01/M15/M17/M18' but the graph INCLUDES M16+M18 and EXCLUDES M15+M17 — "
                     "a self-contradiction. HIGH: epoch is the stale-completion safety mechanism; "
                     "sinks are ghost on 10 modules incl M16/M18 that the spec says to EXCLUDE."},
    "GAP-GRAPH-05-SECURITY-GATE-GHOST": {
        "severity": "P0", "kind": "ghost-sink-port-security",
        "codes": ["GHOST_SECURITY_GATE_DEST"],
        "rationale": "CONN-019 launch_gate->M08, CONN-020 bulk_gate->M10, CONN-021 firewall_enable->"
                     "M04: NONE of M08/M10/M04 declare the named sink input. SYS-009 requires every "
                     "host-visible memory path to pass a reset-default-deny firewall enforced at M10 "
                     "(fabric AW/AR-accept); but M10 has NO firewall/bulk_gate/aperture input, and "
                     "M04's firewall_default_deny/firewall_aperture_enable outputs are DANGLING (no "
                     "graph source). The firewall policy is never delivered to the enforcement "
                     "fabric. P0-BLOCKING per SYS-009."},
    "GAP-GRAPH-06-M04-FIREWALL-DANGLING": {
        "severity": "P0", "kind": "unconsumed-security-output",
        "codes": ["UNCONSUMED_NORMATIVE_OUTPUT"],
        "filter": lambda f: any(t in f["edge"] for t in (
            "firewall_default_deny", "firewall_aperture_enable")),
        "rationale": "M04.firewall_default_deny + firewall_aperture_enable[6] never appear as a "
                     "graph source -> the reset-default-deny firewall policy has no consumer. "
                     "P0 under SYS-009 (an unconsumed enable is NOT enforcement)."},
    "GAP-GRAPH-07-M04-DEBUG-DFT-DANGLING": {
        "severity": "HIGH", "kind": "unconsumed-normative-output",
        "codes": ["UNCONSUMED_NORMATIVE_OUTPUT"],
        "filter": lambda f: any(t in f["edge"] for t in (
            "dft_enable", "jtag_bus_grant", "audit_log", "debug_auth_ok")),
        "rationale": "M04.dft_enable/jtag_bus_grant/audit_log_valid/audit_log_data/debug_auth_ok "
                     "never appear as a graph source. Adjudicated separately: dft_enable/jtag_bus_grant"
                     " = NORMATIVE_FAIL_CLOSED only if the REPLACEMENT path (lifecycle_state->M16/M17,"
                     " sysdbg->M06) is graph-complete AND LOCKED-deny machine-checkable — but "
                     "lifecycle_state->M16/M17/M18 edges are ABSENT (GAP-08), so fail-closed cannot "
                     "yet be certified. audit_log = EVIDENCE_DEFERRED (M05 RDL)."},
    "GAP-GRAPH-08-LIFECYCLE-EDGE-ABSENT": {
        "severity": "HIGH", "kind": "absent-authority-edge",
        "codes": [],  # discovered via subagent, not the validator (consumer ports exist, no edge)
        "manual": [
            "M16.control_interface.lifecycle_state (input w2) — declared, NO producer edge from M04",
            "M16.control_interface.auth_result (input w1) — declared, NO producer edge from M04",
            "M17.system_control.lifecycle_state (input w2) — declared, NO producer edge from M04",
            "M18.system_control.lifecycle_state (input w2) — declared, NO producer edge from M04"],
        "rationale": "M04.lifecycle_state only fans to M03 (CONN-013) + M06 (CONN-014). M16/M17/M18 "
                     "gate destructive/debug behavior on lifecycle_state (M16 also on auth_result) "
                     "but NO edge delivers it. This is why the dft_enable/jtag fail-closed claim "
                     "cannot be certified: the replacement authority path is not graph-complete."},
    "GAP-GRAPH-09-JTAG-DIECHAIN-GHOST": {
        "severity": "MEDIUM", "kind": "ghost-edge-both-ends",
        "codes": ["MISSING_SOURCE_PORT", "GHOST_DEST_PORT"],
        "filter": lambda f: "die_chain_tdi" in f["edge"],
        "rationale": "CONN-059 M18.die_chain_tdi->M17.die_chain_tdi: NEITHER endpoint declares "
                     "die_chain_tdi (M18 has stack_tdi/stack_tdo; M17 has instrument_tdr_*). Fully "
                     "dangling both ends. MEDIUM: DFT multi-die chain, not a host-visible/security "
                     "path; but a real ghost edge."},
    "GAP-GRAPH-10-DIRECTION-ERRORS": {
        "severity": "MEDIUM", "kind": "direction-representation",
        "codes": ["DIRECTION_ERROR_SOURCE", "DIRECTION_ERROR_DEST"],
        "rationale": "CONN-068 M05.irq_pending->M01.irq: M01.irq is declared OUTPUT (top pad) yet is "
                     "used as an edge DEST; CONN-069 M01.lifecycle_strap->M04: M01.lifecycle_strap "
                     "is declared INPUT (top strap) yet used as edge SOURCE. Both are TOP-BOUNDARY "
                     "pins (chip I/O) where the module-internal direction is opposite the "
                     "chip-external flow — a top-level pass-through modeling gap, not a real "
                     "double-drive. MEDIUM: needs explicit top-boundary port-direction convention."},
}

register = {"schema_note": "NEW connection-graph/port-surface findings from the ARCH-C-0008 "
            "correction round. SEPARATE denominator — NOT part of the 24-item Phase-1 Contract-gap "
            "set and NOT part of the 159 RTL-C-0027 findings. Evidence-only; ARCH-C-0008 immutable.",
            "bound_candidate": "ARCH-C-0008", "candidate_digest": "d-4ab1ae13a5dbf8eb725b9c11",
            "denominator_note": "10 new GAP-GRAPH findings; raw validator emitted 83 line-items "
            "which roll up into these 10 classes by consequence (bundle-alias convention is NOT "
            "inflated into per-edge P0s).", "findings": []}

sev_rank = {"P0": 0, "HIGH": 1, "MEDIUM": 2, "LOW": 3}
for fid, spec in CLASSES.items():
    members = []
    for code in spec.get("codes", []):
        for f in by_code.get(code, []):
            if "filter" in spec and not spec["filter"](f):
                continue
            members.append(f["edge"])
    if "manual" in spec:
        members.extend(spec["manual"])
    register["findings"].append({
        "id": fid, "severity": spec["severity"], "kind": spec["kind"],
        "member_count": len(members), "members": members[:20], "rationale": spec["rationale"]})

register["findings"].sort(key=lambda x: sev_rank.get(x["severity"], 9))
register["tally"] = {}
for f in register["findings"]:
    register["tally"][f["severity"]] = register["tally"].get(f["severity"], 0) + 1

out = HERE / "new_findings_register.json"
out.write_text(json.dumps(register, indent=2))
print(f"=== NEW FINDINGS REGISTER ({len(register['findings'])} classes, tally {register['tally']}) ===\n")
for f in register["findings"]:
    print(f"[{f['severity']}] {f['id']} ({f['kind']}) — {f['member_count']} members")
    print(f"    {f['rationale'][:200]}")
    print()
print("written:", out)
