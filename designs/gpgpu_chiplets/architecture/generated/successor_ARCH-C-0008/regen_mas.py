#!/usr/bin/env python3
"""Deterministic regeneration of the REVISED mas.json for the ARCH-C-0008 normative successor.

Applies EXACTLY the 5 Phase-1 REVISE decisions' MAS-byte impact onto the canonical
mas/mas.json (sha fa77ab3a...), mirroring apply_revise.py's contract edits so the MAS and the
contract set stay consistent. Writes the result to the STAGED candidate contract tree at
contract/mas/mas.json (NOT to canonical designs/<d>/mas/mas.json — that is release-promotion-only).

MAS-byte impact of each REVISE (canonical mas.json is authority for which are byte-affecting):
  M01-004  REVISE  M01 +lifecycle_strap[1:0] input (16->17 ports) + new connection M01->M04
  M02-005  REVISE  M02 epoch counter + epoch_broadcast transaction descriptions -> cold-POR-only
  M03-005  REVISE  M03 +3 *_ack inputs (31->34) + level-until-accepted/scoped-reset req notes
  M04-005A REVISE  new connection M04.sysdbg_access_grant -> M06.sysdbg_access_grant (both exist)
  CBB-002  REVISE  NO MAS-byte impact (mas.json carries no module_tree/authority_registry keys;
                   the CBB-library node + authority entry live in the contract integration layer).
                   Asserted, not silently skipped: proven by the mas.json key set.

Deterministic + idempotent: every mutation is guarded on the target's presence, so re-running
against an already-revised MAS is a no-op (0 changes). Byte-canonical: json.dumps(indent=2,
ensure_ascii=False, sort_keys=False) + trailing newline, matching canonical mas.json style.
"""
import json
import sys
from pathlib import Path

ROOT = Path("/home/s8/Babel")
D = ROOT / "designs" / "gpgpu_chiplets"
CANON = D / "mas" / "mas.json"
OUT = Path(__file__).resolve().parent / "contract" / "mas" / "mas.json"

# ── cold-POR-only epoch wording (byte-identical to apply_revise.py so contract+MAS agree) ──
COLD = ("Monotonic 16-bit system reset epoch, broadcast to 14 consumers; increments ONLY on "
        "cold POR-aligned reset-domain init and wraps only on cold POR (M02-005 REVISE, reconciled "
        "to detailed MAS M02 MAS.md §7). Warm/fault per-domain resets do NOT bump the system "
        "epoch; stale-completion across a warm/fault reset is handled by bridge-local per-domain "
        "reset_epoch tags + drain, not by this counter.")
COLD_TX = ("16-bit system epoch broadcast to all 14 consumers, held level; advances once per cold "
           "POR-aligned reset-domain init only (M02-005 REVISE). Not advanced on warm/fault "
           "per-domain reset (bridge-local generation covers those).")


def module(mas, mid):
    for m in mas["modules"]:
        if m.get("module_id") == mid:
            return m
    raise KeyError(mid)


def main():
    mas = json.loads(CANON.read_text())
    log = {"changes": [], "no_ops": [], "assertions": []}

    # sanity: mas.json carries no module_tree/authority_registry keys => CBB-002 is contract-only
    for k in ("module_tree", "authority_registry", "cbb_library"):
        assert k not in mas, f"unexpected MAS key {k}: CBB-002 MAS-impact analysis invalid"
    log["assertions"].append(
        "mas.json has no module_tree/authority_registry/cbb_library key -> CBB-002 has NO MAS-byte "
        "impact (contract-integration-layer only); asserted not skipped.")

    # ── M01-004: add lifecycle_strap[1:0] top input after por_n ──
    m01 = module(mas, "M01")
    names = [p["name"] for p in m01["ports"]]
    if "lifecycle_strap" not in names:
        strap = {
            "name": "lifecycle_strap", "direction": "input", "width": 2,
            "domain": "async_aon", "protocol": "por_latched_strap",
            "note": "M01-004 REVISE: POR-latched lifecycle strap (TEST/DEV/LOCKED). AON/POR-domain "
                    "source, sampled at por_n deassert, sticky thereafter; drives M04.lifecycle_strap. "
                    "Default-deny holds until lifecycle_valid.",
        }
        idx = next(i for i, p in enumerate(m01["ports"]) if p["name"] == "por_n")
        m01["ports"].insert(idx + 1, strap)
        if "port_count" in m01:
            m01["port_count"] = len(m01["ports"])
        log["changes"].append(f"M01 +lifecycle_strap (ports {len(m01['ports'])-1}->{len(m01['ports'])})")
    else:
        log["no_ops"].append("M01.lifecycle_strap already present")

    # ── M02-005: reconcile epoch wording to cold-POR-only ──
    m02 = module(mas, "M02")
    ep = 0
    for cnt in m02.get("counters", []):
        if "reset release cycle" in str(cnt.get("description", "")):
            cnt["description"] = COLD
            ep += 1
    for tx in m02.get("transactions", []):
        if "reset cycle completion" in str(tx.get("description", "")):
            tx["description"] = COLD_TX
            ep += 1
    if ep:
        log["changes"].append(f"M02 epoch wording -> cold-POR-only ({ep} descriptions)")
    else:
        log["no_ops"].append("M02 epoch wording already cold-POR-only")

    # ── M03-005: add 3 *_ack inputs after their reqs + scoped-reset/level-until-accepted notes ──
    m03 = module(mas, "M03")
    mnames = [p["name"] for p in m03["ports"]]
    ACKS = [
        ("dram_init_ack", "M03-005 REVISE: level ack for dram_init_req; req held level-until-accepted; "
                          "completion = ack observed while req high, then req deasserts."),
        ("gpgpu_scoped_reset_ack", "M03-005 REVISE: level ack for gpgpu_scoped_reset_req; "
                          "level-until-accepted; completion on ack."),
        ("hipi_retrain_ack", "M03-005 REVISE: level ack for hipi_retrain_req; level-until-accepted."),
    ]
    added = 0
    for ack_name, note in ACKS:
        if ack_name in mnames:
            continue
        req_name = ack_name.replace("_ack", "_req")
        req_idx = next((i for i, p in enumerate(m03["ports"]) if p.get("name") == req_name), None)
        ack_port = {"name": ack_name, "direction": "input", "width": 1, "domain": "clk_sys",
                    "protocol": "handshake", "note": note}
        if req_idx is not None:
            m03["ports"].insert(req_idx + 1, ack_port)
        else:
            m03["ports"].append(ack_port)
        added += 1
    SCOPE = {
        "dram_init_req": "M03-005 REVISE: req held level until dram_init_ack; targets the DRAM "
                         "init/bring-up sequencer.",
        "hipi_retrain_req": "M03-005 REVISE: req held level until hipi_retrain_ack; targets the HIPI "
                            "link retrain FSM.",
        "gpgpu_scoped_reset_req": "M03-005 REVISE: req held level until gpgpu_scoped_reset_ack; "
                            "SCOPED-RESET TARGET = {M08 gpgpu wrapper + GPU core + M09 gpgpu-side "
                            "epoch}, NOT the system reset tree; completion on ack; re-entrant.",
    }
    scoped = 0
    for p in m03["ports"]:
        if p.get("name") in SCOPE and p.get("note") != SCOPE[p["name"]]:
            p["note"] = SCOPE[p["name"]]
            scoped += 1
    if "port_count" in m03:
        m03["port_count"] = len(m03["ports"])
    if added or scoped:
        log["changes"].append(f"M03 +{added} ack inputs (ports->{len(m03['ports'])}), {scoped} req notes")
    else:
        log["no_ops"].append("M03 acks + req notes already present")

    # ── connections: M01-004 strap edge + M04-005A sysdbg edge (MAS namespace) ──
    conns = mas["connections"]
    existing = {c["connection_id"] for c in conns}
    max_n = max(int(c["connection_id"].split("-")[1]) for c in conns)

    def edge_present(sm, sp, dm, dp):
        return any(c.get("source_module") == sm and c.get("source_port") == sp
                   and c.get("dest_module") == dm and c.get("dest_port") == dp for c in conns)

    def add_edge(sm, sp, dm, dp, proto, width, crossing):
        nonlocal max_n
        if edge_present(sm, sp, dm, dp):
            log["no_ops"].append(f"connection {sm}.{sp}->{dm}.{dp} already present")
            return
        max_n += 1
        cid = f"CONN-{max_n:03d}"
        while cid in existing:
            max_n += 1
            cid = f"CONN-{max_n:03d}"
        conns.append({"connection_id": cid, "source_module": sm, "source_port": sp,
                      "dest_module": dm, "dest_port": dp, "protocol": proto, "width": width,
                      "domain_crossing": crossing})
        existing.add(cid)
        log["changes"].append(f"{cid}: {sm}.{sp}->{dm}.{dp}")

    # M01-004: strap fans from M01 top to M04 policy agent (both ports now exist)
    add_edge("M01", "lifecycle_strap", "M04", "lifecycle_strap", "por_latched_strap", 2,
             "none (async_aon; sampled at POR)")
    # M04-005A: sysdbg_access_grant enforcement edge (M06 declares the consumer input)
    add_edge("M04", "sysdbg_access_grant", "M06", "sysdbg_access_grant", "gate", 1, "none (clk_sys)")

    # ── provenance: bump the MAS candidate/source pointers to the successor lineage ──
    mas["mas_candidate_id"] = "MAS-C-0003"
    mas["source_architecture_candidate_id"] = "ARCH-C-0008"
    mas["predecessor_id"] = "MAS-C-0002"
    mas.setdefault("derivation_fixes", []).append(
        "ARCH-C-0008 normative successor: M01-004 lifecycle_strap top input + CONN M01->M04; "
        "M02-005 cold-POR-only system epoch; M03-005 3 level-until-accepted *_ack inputs + scoped "
        "reset scope; M04-005A sysdbg_access_grant->M06 enforcement edge. CBB-002 = contract-layer "
        "only (no MAS key). Producer-side M03 acks (M14/M08/M11) + M04-005B+ remain fail-closed "
        "architecture obligations (not materialized in MAS).")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(mas, indent=2, ensure_ascii=False) + "\n")

    print("=== MAS regen: changes ===")
    for c in log["changes"]:
        print("  +", c)
    print("=== no-ops (idempotent guards) ===")
    for c in log["no_ops"]:
        print("  =", c)
    print("=== assertions ===")
    for a in log["assertions"]:
        print("  !", a)
    print(f"\nM01 ports: {len(m01['ports'])}  M03 ports: {len(m03['ports'])}  connections: {len(conns)}")
    print("written:", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
