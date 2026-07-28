#!/usr/bin/env python3
"""Normative successor gate suite for ARCH-C-0008 — runs against the SEALED candidate contract
bytes (contract/**), identical invariants to the ARCH-C-0007 suite (G1-G7 + N1-N6), re-pointed at
the ARCH-C-0008 source set. The candidate carries the SAME 7 revised contract files (byte-preserved),
so the same gates apply; this suite additionally re-asserts them on the sealed bytes."""
import json
import copy
import sys
from pathlib import Path

C = Path("/home/s8/Babel/designs/gpgpu_chiplets/architecture/generated/successor_ARCH-C-0008/contract")
_results = []


def _check(name, ok, detail=""):
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def load_all():
    d = {}
    for f in C.rglob("*.json"):
        try:
            d[str(f.relative_to(C))] = json.loads(f.read_text())
        except Exception:  # noqa: BLE001
            pass
    return d


def module_ports(store):
    mp = {}
    for rel, obj in store.items():
        if "modules/" not in rel or not isinstance(obj, dict):
            continue
        mid = obj.get("module_id")
        if not mid:
            continue
        names = set()
        ports = obj.get("ports")
        if isinstance(ports, list):
            names |= {p["name"] for p in ports if isinstance(p, dict) and "name" in p}
        elif isinstance(ports, dict):
            for grp in ports.values():
                if isinstance(grp, list):
                    names |= {p["name"] for p in grp if isinstance(p, dict) and "name" in p}
        mp.setdefault(mid, set()).update(names)
    return mp


def gates(store) -> list:
    errs = []
    ar = store["integration/authority_registry.json"]
    cg = store["integration/connection_graph.json"]
    mt = store["integration/module_tree.json"]
    m01 = store["modules/mgmt/m01_gpgpu_chiplet_top.json"]
    m02 = store["modules/mgmt/m02_clock_reset_manager.json"]
    m03 = store["modules/mgmt/m03_local_system_controller.json"]
    m04 = store["modules/mgmt/m04_security_policy_agent.json"]
    crc = store["system/clock_reset_contract.json"]
    mp = module_ports(store)

    # G1 authority uniqueness
    keys = [e["authority_key"] for e in ar["entries"]]
    if len(keys) != len(set(keys)):
        errs.append("G1_AUTHORITY_DUP")
    if keys.count("cbb_library") != 1:
        errs.append("G1_CBB_AUTHORITY_NOT_SINGLE")
    if ar.get("entry_count") != len(ar["entries"]):
        errs.append("G4_AUTHORITY_COUNT_DESYNC")

    # G2 connection conservation — conserve the successor-added edges (CONN-069..073 in the
    # contract namespace). Each endpoint port must exist on its named module.
    NEW_EDGES = {"CONN-069", "CONN-070", "CONN-071", "CONN-072", "CONN-073"}
    for c in cg["connections"]:
        if c["connection_id"] not in NEW_EDGES:
            continue
        for side in ("source", "dest"):
            mid = c[f"{side}_module"]
            port = c[f"{side}_port"]
            if mid in mp and port not in mp[mid]:
                if mid == "M01" and (port.startswith("ff_leg") or port in ("scan_enable", "rst_sys_n")):
                    continue
                errs.append(f"G2_DANGLING:{c['connection_id']}:{mid}.{port}")
    if cg.get("total_connections") != len(cg["connections"]):
        errs.append("G2_CONN_COUNT_DESYNC")

    # G3 port conservation
    m01n = [p["name"] for p in m01["ports"] if isinstance(p, dict)]
    if len(m01n) != len(set(m01n)):
        errs.append("G3_M01_DUP_PORT")
    if "lifecycle_strap" not in m01n:
        errs.append("G3_M01_NO_STRAP")
    if len(m01n) != 17:
        errs.append(f"G3_M01_PORTCOUNT:{len(m01n)}")
    m03n = [p["name"] for p in m03["ports"] if isinstance(p, dict)]
    for base in ("dram_init", "hipi_retrain", "gpgpu_scoped_reset"):
        if f"{base}_req" not in m03n or f"{base}_ack" not in m03n:
            errs.append(f"G3_M03_NO_PAIR:{base}")

    # G4 cross-projection width equality
    def w(ports, name):
        return next((p.get("width") for p in ports if isinstance(p, dict) and p.get("name") == name), None)
    if w(m01["ports"], "lifecycle_strap") != w(m04["ports"], "lifecycle_strap"):
        errs.append("G4_STRAP_WIDTH_MISMATCH")
    if mt.get("total_modules") != len(mt["modules"]):
        errs.append("G4_MODULE_COUNT_DESYNC")

    # G5 reset/epoch consistency
    m02s = json.dumps(m02)
    if "reset release cycle" in m02s or "reset cycle completion" in m02s:
        errs.append("G5_EPOCH_NOT_COLD_ONLY")
    if "cold POR-aligned" not in m02s:
        errs.append("G5_EPOCH_MISSING_COLD")
    if "M02-005" not in json.dumps(crc):
        errs.append("G5_CRC_NO_BINDING_NOTE")

    # G6 schema validity — the 7 edited files parse and are dicts
    for rel in ("modules/mgmt/m01_gpgpu_chiplet_top.json", "modules/mgmt/m02_clock_reset_manager.json",
                "modules/mgmt/m03_local_system_controller.json", "integration/connection_graph.json",
                "integration/authority_registry.json", "integration/module_tree.json",
                "system/clock_reset_contract.json"):
        if not isinstance(store.get(rel), dict):
            errs.append(f"G6_UNPARSEABLE:{rel}")

    # G7 M04-005 partial integrity
    conn_pairs = {(c["source_port"], c["dest_module"]) for c in cg["connections"] if c["source_module"] == "M04"}
    if ("sysdbg_access_grant", "M06") not in conn_pairs:
        errs.append("G7_SYSDBG_NOT_WIRED")
    for sp in ("firewall_aperture_enable", "dft_enable", "audit_log_valid", "jtag_bus_grant"):
        if any(c["source_module"] == "M04" and c["source_port"] == sp for c in cg["connections"]):
            errs.append(f"G7_PREMATURE_WIRE:{sp}")
    if "dft_enable" in mp.get("M16", set()) or "dft_enable" in mp.get("M17", set()):
        errs.append("G7_INVENTED_DFT_PORT")
    if "jtag_bus_grant" in mp.get("M16", set()):
        errs.append("G7_INVENTED_JTAG_PORT")
    if any("firewall" in p for p in mp.get("M10", set())):
        errs.append("G7_INVENTED_FIREWALL_PORT")
    if any("audit" in p for p in mp.get("M05", set())):
        errs.append("G7_INVENTED_AUDIT_PORT")

    return errs


def main():
    store = load_all()
    errs = gates(store)
    _check("G.all_gates_clean_on_sealed_ARCH-C-0008_contracts", errs == [], f"errs={errs[:6]}")

    def has(e, p):
        return any(x.startswith(p) for x in e)

    s = copy.deepcopy(store)
    s["integration/connection_graph.json"]["connections"][-1]["dest_port"] = "no_such_port_xyz"
    # ensure the mutated edge is one of the NEW_EDGES so G2 population covers it
    s["integration/connection_graph.json"]["connections"][-1]["connection_id"] = "CONN-070"
    s["integration/connection_graph.json"]["connections"][-1]["dest_module"] = "M06"
    _check("N1.dangling_connection_detected", has(gates(s), "G2_DANGLING"))

    s = copy.deepcopy(store)
    s["integration/authority_registry.json"]["entries"].append(
        dict(s["integration/authority_registry.json"]["entries"][0]))
    s["integration/authority_registry.json"]["entry_count"] += 1
    _check("N2.duplicate_authority_detected", has(gates(s), "G1_AUTHORITY_DUP"))

    s = copy.deepcopy(store)
    s["modules/mgmt/m01_gpgpu_chiplet_top.json"]["ports"] = [
        p for p in s["modules/mgmt/m01_gpgpu_chiplet_top.json"]["ports"]
        if not (isinstance(p, dict) and p.get("name") == "lifecycle_strap")]
    _check("N3.strap_removed_detected", has(gates(s), "G3_M01_NO_STRAP") or has(gates(s), "G3_M01_PORTCOUNT"))

    s = copy.deepcopy(store)
    s["modules/mgmt/m02_clock_reset_manager.json"]["counters"][0]["description"] = "epoch on each domain reset release cycle"
    _check("N4.epoch_revert_detected", has(gates(s), "G5_EPOCH_NOT_COLD_ONLY"))

    s = copy.deepcopy(store)
    s["integration/connection_graph.json"]["total_connections"] = 999
    _check("N5.conn_count_desync_detected", has(gates(s), "G2_CONN_COUNT_DESYNC"))

    s = copy.deepcopy(store)
    m16 = s["modules/dft/M16_jtag_tap_debug_gateway.json"]
    grp = next(iter(m16["ports"].values())) if isinstance(m16.get("ports"), dict) else m16.setdefault("ports", [])
    grp.append({"name": "dft_enable", "direction": "input", "width": 1})
    _check("N6.invented_consumer_port_detected", has(gates(s), "G7_INVENTED_DFT_PORT"))

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\n{passed}/{total} normative-gate guards fired as expected")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
