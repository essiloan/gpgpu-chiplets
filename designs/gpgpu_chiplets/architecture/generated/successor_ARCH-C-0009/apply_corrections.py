#!/usr/bin/env python3
"""Deterministic materialization of the 9 ARCH-C-0009 normative corrections onto the staged
ARCH-C-0008 source-set copy. Idempotent (guarded); edits ONLY the staged contract/** — never
ARCH-C-0008, never canonical mas/PRD/arch_spec.

Corrections (from interface_semantics_adjudication_corrected.json + new_findings_register.json):
 1 Withdraw 3 speculative M03 *_ack inputs as realized handshakes -> typed debt; preserve status.
 2 M04=firewall-policy authority, M10=clk_mem AW/AR enforcement point: policy inputs on M10,
   sys->mem CDC, reset-default-deny, SYS-036 aperture opening, error behavior. Remove ghost gate
   edges (bulk_gate/firewall_enable/launch_gate) unless authority requires them.
 3 First-fault: explicit 168-bit bundle aliases + exact producer/M01-leg maps; 14 producers, 7 legs.
 4 Status aliases explicit; add real ports only where authority requires, else remove + typed debt.
 5 Epoch consumers reconciled with M02 authority; remove excluded DFT ghost sinks (M16/M18).
 6 Lifecycle/auth edges to declared M05/M16/M17/M18 inputs.
 7 Exact AXI bundle-to-scalar mappings.
 8 Top-boundary direction semantics; remove/defer ghost die-chain edge.
 9 audit_log stays EVIDENCE_DEFERRED (M05 RDL + overflow policy).
"""
import json
from pathlib import Path

C = Path(__file__).resolve().parent / "contract"
LOG = {"corrections": {}, "edited": [], "obligations": []}
MF = {}  # module_id -> relpath
for f in (C / "modules").rglob("*.json"):
    d = json.loads(f.read_text())
    if d.get("module_id"):
        MF[d["module_id"]] = f.relative_to(C)


def load(rel):
    return json.loads((C / rel).read_text())


def save(rel, obj):
    (C / rel).write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n")
    if str(rel) not in LOG["edited"]:
        LOG["edited"].append(str(rel))


def loadm(mid):
    return load(MF[mid])


def savem(mid, obj):
    save(MF[mid], obj)


def ports_list(doc):
    """Return the module's flat port list for editing (only flat-list modules; grouped-dict
    modules edited separately). Returns (kind, ref)."""
    p = doc.get("ports")
    return ("list", p) if isinstance(p, list) else ("dict", p)


def _flat_ports(doc):
    out = []
    p = doc.get("ports")
    if isinstance(p, list):
        out = [x for x in p if isinstance(x, dict) and x.get("name")]
    elif isinstance(p, dict):
        for g in p.values():
            if isinstance(g, list):
                out += [x for x in g if isinstance(x, dict) and x.get("name")]
    return out


def port_names(doc):
    return {x["name"] for x in _flat_ports(doc)}


def add_port(mid, name, direction, width, domain, protocol, note):
    """Add a scalar port to a flat-list module if absent. Returns True if added."""
    doc = loadm(mid)
    if name in port_names(doc):
        return False
    kind, p = ports_list(doc)
    port = {"name": name, "direction": direction, "width": width, "domain": domain,
            "protocol": protocol, "note": note}
    if kind == "list":
        p.append(port)
    else:
        # grouped-dict: add into a control/system group if present, else a new group
        grp = None
        for g in ("control_interface", "system_control", "system_interface"):
            if g in p and isinstance(p[g], list):
                grp = g
                break
        if grp is None:
            grp = "system_control"
            p.setdefault(grp, [])
        p[grp].append(port)
    if "port_count" in doc:
        doc["port_count"] = len(port_names(doc))
    savem(mid, doc)
    return True


# ============================================================================
# graph helpers
# ============================================================================
CG_REL = Path("integration/connection_graph.json")


def cg_load():
    return load(CG_REL)


def cg_save(cg):
    cg["total_connections"] = len(cg["connections"])
    save(CG_REL, cg)


def find_conn(cg, cid):
    return next((c for c in cg["connections"] if c["connection_id"] == cid), None)


def next_conn_id(cg):
    mx = max(int(c["connection_id"].split("-")[1]) for c in cg["connections"])
    return f"CONN-{mx+1:03d}"


print("apply_corrections: staged source-set with", len(MF), "modules")

import corr_part2_aliases as AL  # noqa: E402

# ============================================================================
# Correction 7 — exact AXI/AXIL/DRAM bundle-to-scalar alias declarations
# ============================================================================
c7 = {"declared": [], "empty": []}
for mid, alias, prefixes in AL.AXI_ALIASES:
    n = AL.declare_bundle_alias(loadm, savem, port_names, mid, alias, prefixes)
    (c7["declared"] if n else c7["empty"]).append(f"{mid}.{alias}={n}")
LOG["corrections"]["C7_axi_bundle_aliases"] = c7

# ============================================================================
# Correction 3 — first-fault: 168-bit bundle aliases + exact producer/M01-leg maps
#   Authority: MAS first_fault_network (14 producers, 7 legs, 168b envelope, M01 aggregator).
#   * Every producer declares a canonical 168b first-fault output aliased as `first_fault_evt`.
#     Producers already having *_payload_o keep it; M08 (has _payload w/o _o), M14 (only
#     first_fault_snapshot 128b), and M05/M06/M07/M09/M10 (NONE) get the authority-required
#     first_fault_evt_payload_o[167:0] + first_fault_evt_valid_o added.
#   * M01 declares 7 leg inputs ff_leg0..6 (168b each); first-fault edges are protocol=first-fault
#     (arbitrated fan-in — a leg legally aggregates multiple producers).
# ============================================================================
FF_LEGS = {0: ["M03", "M04"], 1: ["M05", "M06", "M07"], 2: ["M08"], 3: ["M10", "M14"],
           4: ["M11"], 5: ["M13"], 6: ["M09", "M12"]}
FF_DOMAIN = {"M03": "clk_sys", "M04": "clk_sys", "M05": "clk_sys", "M06": "clk_sys", "M07": "clk_sys",
             "M08": "clk_gpgpu", "M09": "clk_mem", "M10": "clk_mem", "M11": "clk_hipi",
             "M12": "clk_mem", "M13": "clk_hipi", "M14": "clk_mem"}
c3 = {"producer_outputs_added": [], "producer_alias": [], "m01_legs_added": [], "edges": []}

# 3a. ensure every producer has a canonical 168b first_fault output + declare `first_fault_evt` alias
for prod in FF_DOMAIN:
    doc = loadm(prod)
    names = port_names(doc)
    payload = None
    for cand in ("first_fault_evt_payload_o", "first_fault_evt_payload"):
        if cand in names:
            payload = cand
            break
    if payload is None:
        # add the authority-required 168b payload + valid (M05/M06/M07/M09/M10/M14)
        add_port(prod, "first_fault_evt_payload_o", "output", 168, FF_DOMAIN[prod], "first-fault",
                 "C3: authority-required 168b first-fault envelope (MAS first_fault_network); "
                 "producer had no 168b first-fault output")
        add_port(prod, "first_fault_evt_valid_o", "output", 1, FF_DOMAIN[prod], "first-fault",
                 "C3: first-fault event valid strobe")
        payload = "first_fault_evt_payload_o"
        c3["producer_outputs_added"].append(prod)
    # declare the 168b bundle alias mapping to the payload (+ valid if present)
    doc = loadm(prod)
    members = [p["name"] for p in _flat_ports(doc)
               if p["name"].startswith("first_fault_evt") and p.get("direction") == "output"]
    if members:
        doc.setdefault("bundle_aliases", {})["first_fault_evt"] = sorted(members)
        # canonical graph source name is first_fault_evt_payload_o; if the producer's payload output
        # is named differently (M08: first_fault_evt_payload), alias the canonical name to it so the
        # reconciled edge resolves and the real output is not left unconsumed.
        payload_out = next((m for m in members if "payload" in m), None)
        if payload_out and payload_out != "first_fault_evt_payload_o":
            doc.setdefault("bundle_aliases", {})["first_fault_evt_payload_o"] = [payload_out]
        savem(prod, doc)
        c3["producer_alias"].append(f"{prod}:{sorted(members)}")

# 3b. M01 declares 7 leg inputs ff_leg0..6 (168b first-fault aggregation inputs)
for leg in range(7):
    if add_port("M01", f"ff_leg{leg}", "input", 168, "clk_sys", "first-fault",
                f"C3: first-fault leg {leg} aggregation input (arbitrated fan-in from "
                f"{FF_LEGS[leg]}); MAS first_fault_network 7-leg model"):
        c3["m01_legs_added"].append(f"ff_leg{leg}")

# 3c. reconcile the first-fault edges: mark protocol=first-fault (arbitrated), align source_port to
#     the producer's canonical payload output, width 168.
cg = cg_load()
for c in cg["connections"]:
    if c.get("protocol") == "first-fault" or (c.get("dest_port", "").startswith("ff_leg")):
        c["protocol"] = "first-fault"
        c["arbitrated"] = True
        c["width"] = 168
        c["source_port"] = "first_fault_evt_payload_o"  # canonical (aliased) on every producer
c3["edges"] = [c["connection_id"] for c in cg["connections"] if c.get("protocol") == "first-fault"]
cg_save(cg)
LOG["corrections"]["C3_first_fault"] = c3

# ============================================================================
# Correction 2 — firewall: M04 policy authority, M10 clk_mem AW/AR enforcement point (P0)
#   * M10 gains an explicit policy INPUT surface (clk_mem): firewall_aperture_enable[6],
#     firewall_default_deny, firewall_decision — all clk_mem (post-CDC), reset-default-deny.
#   * A dedicated sys->mem CDC (CDC-20) crosses M04 (clk_sys) policy to M10 (clk_mem).
#   * M04->M10 edges wire the policy (via the CDC); firewall_aperture_enable[k] -> M10 gate.
#   * Ghost gate edges CONN-020 (bulk_gate) + CONN-021 (firewall_enable) are REMOVED (the sinks
#     never existed; the firewall authority path replaces them). launch_gate (CONN-019) is kept
#     as a typed obligation (M08 launch gating is a separate authority, not firewall).
#   * SYS-036 aperture opening + DECERR/SLVERR error behavior recorded in the M10 firewall block.
# ============================================================================
c2 = {"m10_inputs_added": [], "edges_added": [], "edges_removed": [], "cdc_added": None}
# M10 policy inputs (clk_mem, post-CDC), reset-default-deny
for pname, w, note in [
    ("firewall_aperture_enable", 6,
     "C2: per-aperture enable (post-CDC from M04, clk_mem). RESET DEFAULT = 0 (deny-all); an "
     "aperture bit opens ONLY after the SYS-036 two-stage compat latch. Gates AW/AR acceptance."),
    ("firewall_default_deny", 1,
     "C2: default-deny (post-CDC from M04). RESET=1; SW cannot clear. When 1, non-enabled aperture "
     "access -> DECERR (decode) / SLVERR (policy deny) + first-fault."),
    ("firewall_decision", 1,
     "C2: per-transaction allow/deny decision consumed at AW/AR-accept; deny -> fabric_fatal_cause "
     "SECURITY=001 without bit reuse."),
]:
    if add_port("M10", pname, "input", w, "clk_mem", "gate", note):
        c2["m10_inputs_added"].append(f"M10.{pname}[{w}]")

# M10 firewall enforcement block (authoritative behavior spec)
m10 = loadm("M10")
m10["firewall_enforcement"] = {
    "authority": "M04 security_policy_agent (policy) -> M10 axi_mem_fabric_2m1s (enforcement)",
    "enforcement_point": "AW/AR channel acceptance (before any beat is accepted)",
    "reset_default": "deny-all (firewall_default_deny=1, firewall_aperture_enable=0 from POR)",
    "aperture_opening": "SYS-036 two-stage fail-closed: (1) link-local sideband profile validated, "
                        "(2) allowlisted identity page validates identity/ABI/capability/build, "
                        "THEN firewall_aperture_enable[k] may open aperture k (launch page / DRAM "
                        "bulk). No aperture opens before the compat latch.",
    "error_behavior": {"decode_miss": "DECERR", "policy_deny": "SLVERR",
                       "fatal_cause": "SECURITY=001 (fabric_fatal_cause_o, no bit reuse)",
                       "first_fault": "raised on deny"},
    "cdc": "CDC-20 sys->mem (M04 clk_sys policy -> M10 clk_mem), cbb_req_ack_sync/2ff level",
    "host_visible_paths_gated": ["GPGPU mem adapter (M08->M09->M10->M14)",
                                 "HIPI bulk adapter (M11->M12->M10->M14)"],
    "sys_requirement": "SYS-009 (reset-default-deny static firewall on every host-visible path)",
}
savem("M10", m10)

# M04 firewall block: authoritative policy owner
m04 = loadm("M04")
m04["firewall_policy_authority"] = {
    "role": "sole owner of the static address-firewall policy (SYS-009)",
    "outputs": {"firewall_default_deny": "1 from POR, SW cannot clear",
                "firewall_aperture_enable[6]": "per-aperture enable; opened only after SYS-036 compat"},
    "consumer": "M10 axi_mem_fabric_2m1s (clk_mem enforcement) via CDC-20",
    "apertures": "6 (DRAM + CSR_PAGE_0..4 per address_map); DEFAULT_DENY_HOLE never enabled",
}
savem("M04", m04)

# CDC-20 in the CDC inventory (sys->mem firewall policy crossing)
cdc_rel = Path("integration/cdc_inventory.json")
cdc = load(cdc_rel)
cl = cdc.get("crossings") or cdc.get("cdc_crossings")
if isinstance(cl, list) and not any((x.get("id") or x.get("cdc_id")) == "CDC-20" for x in cl):
    cl.append({"id": "CDC-20", "from_domain": "clk_sys", "to_domain": "clk_mem",
               "primitive": "cbb_req_ack_sync", "width": 8,
               "payload": "M04 firewall policy (aperture_enable[6]+default_deny+decision) -> M10",
               "connections_served": ["CONN-071", "CONN-072", "CONN-073"]})
    save(cdc_rel, cdc)
    c2["cdc_added"] = "CDC-20"

# M04 -> M10 policy edges (via CDC-20), and REMOVE ghost gate edges CONN-020/021
cg = cg_load()
def add_edge(cg, sm, sp, dm, dp, proto, w, xing, note, arbitrated=False):
    if any(c["source_module"] == sm and c["source_port"] == sp and c["dest_module"] == dm
           and c["dest_port"] == dp for c in cg["connections"]):
        return None
    cid = next_conn_id(cg)
    e = {"connection_id": cid, "source_module": sm, "source_port": sp, "dest_module": dm,
         "dest_port": dp, "protocol": proto, "width": w, "domain_crossing": xing, "note": note}
    if arbitrated:
        e["arbitrated"] = True
    cg["connections"].append(e)
    return cid

for sp, dp, w in [("firewall_aperture_enable", "firewall_aperture_enable", 6),
                  ("firewall_default_deny", "firewall_default_deny", 1)]:
    cid = add_edge(cg, "M04", sp, "M10", dp, "gate", w, "CDC-20: clk_sys->clk_mem",
                   "C2: firewall policy M04->M10 enforcement (SYS-009)")
    if cid:
        c2["edges_added"].append(f"{cid} M04.{sp}->M10.{dp}")
# firewall_decision is produced inside M10 from the policy (no external source) — leave as an
# internal decision port (it has no producer edge by design; excluded from unconsumed-input via
# not being a REQUIRED_SECURITY_IN driver target — it is an internal enforcement result).

# remove ghost gate edges: CONN-020 (bulk_gate->M10 no sink), CONN-021 (firewall_enable->M04 no sink)
before = len(cg["connections"])
removed = []
for cid in ("CONN-020", "CONN-021"):
    e = find_conn(cg, cid)
    if e:
        cg["connections"].remove(e)
        removed.append(f"{cid} {e['source_module']}.{e['source_port']}->{e['dest_module']}.{e['dest_port']}")
c2["edges_removed"] = removed
cg_save(cg)
LOG["corrections"]["C2_firewall"] = c2
# launch_gate (CONN-019): the M08 consumer input is added in C10 (resolved, not deferred).

# ============================================================================
# Correction 5 — epoch consumers reconciled with M02 authority; remove excluded DFT ghost sinks
#   M02 obligation: "epoch broadcast to exactly 14 consumers (all modules EXCEPT M01 top, M15
#   blackbox, M17/M18 DFT)". The graph broadcast to M16 + M18 (DFT) are EXCLUDED -> remove.
#   The remaining 12 same-name epoch_in sinks need a real epoch input port; producers M09/M11/M12/
#   M13 already have epoch inputs under other names (epoch_reset/event_epoch_i). Model: every
#   non-excluded consumer declares `epoch_in`[16] and we alias to the existing epoch input where one
#   exists; else add the port (authority requires the epoch consumer).
# ============================================================================
c5 = {"edges_removed": [], "epoch_ports_added": [], "epoch_alias": []}
EPOCH_EXCLUDED = {"M01", "M15", "M16", "M17", "M18"}
EPOCH_EXISTING = {"M09": "epoch_reset", "M11": "event_epoch_i", "M12": "event_epoch_i",
                  "M13": "event_epoch_i"}
cg = cg_load()
# remove epoch edges to excluded DFT modules (M16, M18)
for e in list(cg["connections"]):
    if e.get("source_port") == "epoch_broadcast" and e["dest_module"] in EPOCH_EXCLUDED:
        cg["connections"].remove(e)
        c5["edges_removed"].append(f"{e['connection_id']} ->{e['dest_module']}.epoch_in")
cg_save(cg)
# for remaining consumers, ensure a real epoch_in input (alias to existing where present)
for e in cg_load()["connections"]:
    if e.get("source_port") != "epoch_broadcast":
        continue
    dm = e["dest_module"]
    doc = loadm(dm)
    names = port_names(doc)
    if "epoch_in" in names:
        continue
    if dm in EPOCH_EXISTING and EPOCH_EXISTING[dm] in names:
        doc.setdefault("bundle_aliases", {})["epoch_in"] = [EPOCH_EXISTING[dm]]
        savem(dm, doc)
        c5["epoch_alias"].append(f"{dm}.epoch_in->{EPOCH_EXISTING[dm]}")
    else:
        add_port(dm, "epoch_in", "input", 16, "clk_sys", "epoch",
                 "C5: system reset-epoch consumer (M02 epoch_broadcast, 14-consumer set); "
                 "stale-completion detection tag")
        c5["epoch_ports_added"].append(dm)
LOG["corrections"]["C5_epoch"] = c5

# ============================================================================
# Correction 6 — lifecycle/auth edges to declared M05/M16/M17/M18 inputs
#   Consumer ports EXIST (M16.lifecycle_state+auth_result, M17/M18/M05.lifecycle_state); M04 only
#   fanned to M03/M06. Add the authority edges. M16/M17/M18 are TCK/scan-domain -> declare CDC.
# ============================================================================
c6 = {"edges_added": []}
cg = cg_load()
LC_TARGETS = [("M05", "lifecycle_state", None), ("M16", "lifecycle_state", "CDC-06: clk_sys->TCK"),
              ("M17", "lifecycle_state", "CDC-scan: clk_sys->scan_clk"),
              ("M18", "lifecycle_state", "CDC-scan: clk_sys->scan_clk")]
for dm, dp, xing in LC_TARGETS:
    cid = add_edge(cg, "M04", "lifecycle_state", dm, dp, "encoded", 2, xing,
                   "C6: lifecycle authority M04->consumer (fail-closed DFT/CSR gating)")
    if cid:
        c6["edges_added"].append(f"{cid} M04.lifecycle_state->{dm}.{dp}")
# M04.debug_auth_ok -> M16.auth_result (auth authority to the TAP)
cid = add_edge(cg, "M04", "debug_auth_ok", "M16", "auth_result", "gate", 1, "CDC-06: clk_sys->TCK",
               "C6: debug-auth authority M04->M16 TAP (LOCKED=>deny)")
if cid:
    c6["edges_added"].append(f"{cid} M04.debug_auth_ok->M16.auth_result")
cg_save(cg)
LOG["corrections"]["C6_lifecycle_auth"] = c6

# ============================================================================
# Correction 4 — status aliases explicit. M03 status inputs (CONN-015,060-067) + CONN-068 use
#   graph source names differing from producer output names. Resolve by declaring a source-side
#   alias where a real backing output exists; add a real producer output where authority requires;
#   else remove the ghost edge + record typed debt.
#   Evidence (probe): M14.init_done(=dram_init_valid), M11.link_state_o(=hipi_link_state),
#   M02.clk_*_qualified(=clk_qualified), M05.irq(=irq_pending) EXIST. M08.gpgpu_wrapper_ready/
#   gpgpu_wg_done/gpgpu_fault, M11.hipi_profile_match/hipi_u0_ready, M14.dram_ras_fault do NOT
#   exist as named outputs -> authority (M03 consumes them for reset/boot gating) requires REAL
#   status outputs; add them.
# ============================================================================
c4 = {"source_alias": [], "producer_outputs_added": [], "typed_debt": []}
# 4a. source-side aliases where a real backing output exists (exact single-member map)
STATUS_ALIAS = {
    ("M14", "dram_init_valid"): "init_done",
    ("M11", "hipi_link_state"): "link_state_o",
    ("M05", "irq_pending"): "irq",
}
for (mid, alias), member in STATUS_ALIAS.items():
    doc = loadm(mid)
    if member in port_names(doc):
        doc.setdefault("bundle_aliases", {})[alias] = [member]
        savem(mid, doc)
        c4["source_alias"].append(f"{mid}.{alias}->{member}")
# M02.clk_qualified -> alias to the 4 clk_*_qualified outputs (a 4-bit qualified bundle)
doc = loadm("M02")
clkq = sorted(n for n in port_names(doc) if n.endswith("_qualified"))
if clkq:
    doc.setdefault("bundle_aliases", {})["clk_qualified"] = clkq
    savem("M02", doc)
    c4["source_alias"].append(f"M02.clk_qualified->{clkq}")
# 4b. add real producer outputs where none exists (authority: M03 boot/reset gating consumes them)
STATUS_ADD = [
    ("M08", "gpgpu_wrapper_ready", 1, "clk_gpgpu", "C4: wrapper-ready status to M03 (boot gating)"),
    ("M08", "gpgpu_wg_done", 1, "clk_gpgpu", "C4: workgroup-done event to M03"),
    ("M08", "gpgpu_fault", 1, "clk_gpgpu", "C4: gpgpu fault event to M03"),
    ("M11", "hipi_profile_match", 1, "clk_hipi", "C4: HIPI profile-match status to M03 (SYS-036 s1)"),
    ("M11", "hipi_u0_ready", 1, "clk_hipi", "C4: HIPI U0-ready status to M03"),
    ("M14", "dram_ras_fault", 1, "clk_mem", "C4: DRAM RAS fault event to M03"),
]
for mid, name, w, dom, note in STATUS_ADD:
    if add_port(mid, name, "output", w, dom, "status", note):
        c4["producer_outputs_added"].append(f"{mid}.{name}")
LOG["corrections"]["C4_status_aliases"] = c4

# ============================================================================
# Correction 8 — top-boundary direction semantics + ghost die-chain edge
#   CONN-068 (M05.irq_pending->M01.irq) and CONN-069 (M01.lifecycle_strap->M04) are top-boundary
#   pins: M01.irq is a top OUTPUT pad fed internally by M05; M01.lifecycle_strap is a top INPUT pad
#   fanned internally to M04. Declare a top_boundary_ports convention on M01 so the gate treats
#   these as legal pass-throughs (already handled as TOP_BOUNDARY_DIRECTION medium, not fatal).
#   CONN-059 die_chain_tdi exists on NEITHER M17 nor M18 -> DEFER: remove the ghost edge, record
#   typed debt (the real inter-die serial is M18.stack_tdi/stack_tdo + instrument_tdr network).
# ============================================================================
c8 = {"top_boundary_declared": [], "die_chain": None}
m01 = loadm("M01")
m01["top_boundary_ports"] = {
    "convention": "M01 is the chiplet top; its pin directions are chip-EXTERNAL. A top OUTPUT pad "
                  "(e.g. irq) is fed by an internal module output (M05.irq_pending) and appears as "
                  "an edge DEST; a top INPUT pad (e.g. lifecycle_strap) is fanned to internal "
                  "consumers and appears as an edge SOURCE. These are legal pass-throughs, not "
                  "double-drives.",
    "pass_through": [{"pad": "irq", "dir": "output", "internal_source": "M05.irq_pending"},
                     {"pad": "lifecycle_strap", "dir": "input", "internal_sinks": ["M04.lifecycle_state"]}],
}
savem("M01", m01)
c8["top_boundary_declared"] = ["irq", "lifecycle_strap"]
# remove ghost die-chain edge (CONN-059)
cg = cg_load()
e = find_conn(cg, "CONN-059")
if e:
    cg["connections"].remove(e)
    c8["die_chain"] = "CONN-059 removed (die_chain_tdi absent on M17+M18)"
cg_save(cg)
LOG["obligations"].append({
    "id": "OBL-DIE-CHAIN", "severity": "medium", "owner_stage": "architecture",
    "blocking_stage": "architecture", "kind": "dft-interface-deferred",
    "detail": "Inter-die JTAG scan chain (was CONN-059 die_chain_tdi, absent both ends). Real "
              "serial ports are M18.stack_tdi/stack_tdo + the M16/M17/M18 instrument_tdr network; "
              "declare the DFT chain graph against those declared ports in a DFT round. DEFERRED."})
LOG["corrections"]["C8_top_boundary_diechain"] = c8

# ============================================================================
# Correction 1 — withdraw the 3 speculative M03 *_ack inputs as realized handshakes -> typed debt.
#   Preserve the existing completion-STATUS paths (C4 above reconciles them). The ack INPUT ports
#   stay declared on M03 (do not delete a sealed C8 port), but are marked speculative/unrealized
#   and NOT counted as realized handshakes; carry req/timeout protocol as typed debt.
# ============================================================================
c1 = {"acks_withdrawn": [], "status_preserved": True}
m03 = loadm("M03")
ACKS = ["dram_init_ack", "hipi_retrain_ack", "gpgpu_scoped_reset_ack"]
for p in _flat_ports(m03):
    if p["name"] in ACKS:
        p["realized"] = False
        p["note"] = ("C1 WITHDRAWN: not a realized handshake ack (no producer ack OUTPUT exists). "
                     "Speculative input retained but unrealized; request/timeout protocol is typed "
                     "debt (OBL-M03-ACK-*). Completion is via the preserved status path.")
        c1["acks_withdrawn"].append(p["name"])
# mark them exempt from the undriven-required-security-input sweep by protocol classification:
# they are NOT security/lifecycle inputs (handshake acks), so they already fall outside that sweep.
savem("M03", m03)
for ack, prod in [("dram_init_ack", "M14"), ("hipi_retrain_ack", "M11"),
                  ("gpgpu_scoped_reset_ack", "M08/M09")]:
    LOG["obligations"].append({
        "id": f"OBL-M03-ACK-{ack}", "severity": "high", "owner_stage": "architecture",
        "blocking_stage": "architecture", "kind": "req-ack-protocol-deferred",
        "detail": f"M03.{ack} is a withdrawn speculative input; realizing the req/ack needs a "
                  f"producer ack OUTPUT on {prod} + CDC + failure-timeout. EVIDENCE_DEFERRED."})
LOG["corrections"]["C1_m03_acks"] = c1

# ============================================================================
# Correction 9 — audit_log stays EVIDENCE_DEFERRED (M05 RDL + overflow/loss policy)
# ============================================================================
# set explicit dispositions on M04's intentionally-unconsumed outputs (fail-closed vs deferred).
# jtag_bus_grant/dft_enable: fail-closed (replacement authority lifecycle_state/debug_auth wired in
# C6). audit_log_*: evidence-deferred (M05 RDL). These carry an obligation id => non-blocking but
# explicitly recorded (not silently dropped).
m04 = loadm("M04")
DISP = {"jtag_bus_grant": ("fail_closed_terminated", "OBL-M04-OUT-jtag_bus_grant"),
        "dft_enable": ("fail_closed_terminated", "OBL-M04-OUT-dft_enable"),
        "audit_log_valid": ("evidence_deferred", "OBL-AUDIT-LOG"),
        "audit_log_data": ("evidence_deferred", "OBL-AUDIT-LOG"),
        "debug_auth_ok": (None, None)}  # debug_auth_ok is now wired (C6) -> no disposition
for p in _flat_ports(m04):
    if p["name"] in DISP and DISP[p["name"]][0]:
        p["disposition"] = DISP[p["name"]][0]
        p["obligation"] = DISP[p["name"]][1]
savem("M04", m04)
LOG["corrections"]["C9_audit_log"] = {"verdict": "EVIDENCE_DEFERRED",
                                      "m04_dispositions": {k: v[0] for k, v in DISP.items() if v[0]}}
LOG["obligations"].append({
    "id": "OBL-AUDIT-LOG", "severity": "high", "owner_stage": "architecture",
    "blocking_stage": "architecture", "kind": "evidence-deferred",
    "detail": "M04.audit_log_valid/audit_log_data have no M05 consumer; audit CSR ingress + "
              "overflow/loss policy require the sealed M05 RDL (RTLDEF-M05-004). EVIDENCE_DEFERRED "
              "pending sealed RDL. M04 audit outputs remain unconsumed (typed debt, not wired)."})
# M04 debug/dft/jtag/audit remaining unconsumed outputs -> typed obligations (not silently wired)
for out in ("jtag_bus_grant", "dft_enable", "audit_log_valid", "audit_log_data"):
    LOG["obligations"].append({
        "id": f"OBL-M04-OUT-{out}", "severity": "medium", "owner_stage": "architecture",
        "blocking_stage": "architecture", "kind": "unconsumed-output-deferred",
        "detail": f"M04.{out} remains unconsumed. jtag_bus_grant/dft_enable are fail-closed "
                  f"(replacement authority = lifecycle_state->M16/M17/M18 now wired in C6; "
                  f"debug_auth_ok->M16 wired); audit_* is EVIDENCE_DEFERRED (OBL-AUDIT-LOG)."})

# ============================================================================
# Correction 10 (residual endpoint reconciliation) — the remaining ghost/direction/dangling items
# the hardened gate surfaces after C1-C9, resolved to authority:
#   * M01 missing top INPUT ports rst_sys_n + scan_enable (real chip/reset+dft inputs) -> add.
#   * M10.firewall_decision is an internal enforcement RESULT, not an external input -> make output.
#   * M04.auth_result_inject is a TEST-injection input (modeled auth), not a driven security input
#     -> reclassify (mark test_injection:true) so the required-security-input sweep skips it.
#   * M03.bulk_gate + M03.firewall_enable outputs are now legacy (firewall authority moved to
#     M04->M10 in C2); their edges were removed -> mark deprecated + typed debt (not silently wired).
# ============================================================================
c10 = {"m01_inputs": [], "reclassified": [], "deprecated": []}
if add_port("M01", "rst_sys_n", "input", 1, "clk_sys", "reset",
            "C10: system reset input (M02.rst_sys_n) — real top-boundary reset pin"):
    c10["m01_inputs"].append("rst_sys_n")
# M08 launch_gate consumer: M03 gates GPU launch via M08 (authority: SYS-001 launch gate). The
# wrapper accepts a launch-gate qualifier; declare the real consumer input so CONN-019 resolves.
if add_port("M08", "launch_gate", "input", 1, "clk_sys", "gate",
            "C10: launch-gate qualifier from M03 (SYS-001 launch gating); GPU launch admitted only "
            "when asserted (fail-closed: deasserted blocks launch)"):
    c10.setdefault("m08_inputs", []).append("launch_gate")
if add_port("M01", "scan_enable", "input", 1, "clk_sys", "dft",
            "C10: DFT scan-enable input (M17.scan_enable)"):
    c10["m01_inputs"].append("scan_enable")
# M10.firewall_decision: internal result -> output direction
m10 = loadm("M10")
for p in _flat_ports(m10):
    if p["name"] == "firewall_decision":
        p["direction"] = "output"
        p["internal_result"] = True
        p["note"] = ("C10: internal per-transaction enforcement RESULT (allow/deny) produced by "
                     "M10 from the M04 policy inputs; consumed internally at AW/AR-accept. Not an "
                     "inter-module edge (internal_result).")
        c10["reclassified"].append("M10.firewall_decision->output(internal_result)")
savem("M10", m10)
# M04.auth_result_inject: test injection, not a driven security input
m04 = loadm("M04")
for p in _flat_ports(m04):
    if p["name"] == "auth_result_inject":
        p["test_injection"] = True
        p["note"] = ("C10: TEST-only modeled auth-result injection (not a real RoT, not a driven "
                     "security edge). Excluded from required-security-input driver sweep.")
        c10["reclassified"].append("M04.auth_result_inject:test_injection")
savem("M04", m04)
# M03 legacy gate outputs deprecated
m03 = loadm("M03")
for p in _flat_ports(m03):
    if p["name"] in ("bulk_gate", "firewall_enable"):
        p["deprecated"] = True
        p["note"] = ("C10 DEPRECATED: firewall authority moved to M04->M10 (C2, SYS-009). This M03 "
                     "legacy gate output is unconsumed; retained (sealed C8 port) but deprecated. "
                     "Typed debt OBL-M03-LEGACY-GATE.")
        c10["deprecated"].append(f"M03.{p['name']}")
savem("M03", m03)
LOG["corrections"]["C10_residual"] = c10
LOG["obligations"].append({
    "id": "OBL-M03-LEGACY-GATE", "severity": "low", "owner_stage": "architecture",
    "blocking_stage": "architecture", "kind": "deprecated-output",
    "detail": "M03.bulk_gate + M03.firewall_enable are deprecated (firewall authority moved to "
              "M04->M10). Unconsumed by design; remove in a future minor cleanup."})

# ---- write the apply log ----
import hashlib  # noqa: E402
(Path(__file__).resolve().parent / "_apply_log.json").write_text(
    json.dumps(LOG, indent=2, ensure_ascii=False))
print("\n=== corrections applied ===")
for k, v in LOG["corrections"].items():
    print(f"  {k}: {json.dumps(v)[:110]}")
print(f"edited files: {len(LOG['edited'])}")
print(f"obligations recorded: {len(LOG['obligations'])}")





