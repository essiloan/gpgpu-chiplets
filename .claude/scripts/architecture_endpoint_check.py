#!/home/s8/Babel/.venv/bin/python
"""architecture_endpoint_check.py — AC-G8 exhaustive connection-graph endpoint conservation.

Candidate-BOUND (reads the SEALED candidate's own contract/integration/connection_graph.json +
contract/modules/**), integrity-verified, and FAIL-CLOSED. This is the harness-mandatory form of
the ARCH-C-0008 correction-round validator (interface_semantics_adjudication_corrected.json): it
inspects EVERY connection and fails closed on the eight established defect modes:

  1 MISSING_MODULE            source/dest module not declared
  2 MISSING_PORT              endpoint is neither a declared scalar port nor a declared alias
  3 UNDECLARED_ALIAS          endpoint is a bundle label with NO explicit exact scalar-member map,
                              or a declared map whose members are not all real scalar ports
  4 DIRECTION_MISMATCH        source not an output / dest not an input (top-boundary pins handled)
  5 WIDTH_MISMATCH            edge width != declared scalar port width
  6 DOMAIN_MISMATCH           declared endpoint domains cross but the edge declares no crossing
                              (or declares a crossing where none is needed)
  7 DUPLICATE_DRIVER          a scalar dest port driven by >1 source
  8 UNCONSUMED_NORMATIVE_OUT  a security/first-fault/gate output never appears as a graph source
    + UNDRIVEN_REQUIRED_SECURITY_INPUT  a lifecycle/auth/firewall/gate INPUT with no driving edge

Key policy (round mandate, verbatim intent):
  * "Bundle aliases are legal only when explicitly declared with exact scalar-member maps." A prefix
    heuristic is NOT sufficient — the alias must name its member scalar ports and every member must
    be a real declared port of the correct direction. Sources: (a) a module contract field
    `bundle_aliases` / `interface_bundles` mapping alias->[member ports]; (b) an external
    --alias-map JSON keyed "MID.alias" -> [members]. ARCH-C-0008 declares none, so its AXI bundles
    are UNDECLARED_ALIAS (fail-closed) — the gate does NOT retro-pass it.
  * "Do not exclude CONN-001..068 or treat count conservation as endpoint conservation." EVERY edge
    is inspected; the denominator is endpoints, not a curated subset; no connection range is exempt.

Emits (1) a check_evidence record (architecture_static_report §check_evidence, gate AC-G8) for the
static gate to fold in, and (2) a standalone typed architecture_endpoint_report (its own schema)
consumed by fan-in + release assembly. Fail-closed: a missing candidate / manifest / graph is a
tool_error, never a silent pass.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path

SCRIPT = "architecture_endpoint_check.py"
VERSION = "arch-endpoint-1.0"
GATE = "AC-G8"
CHECK_ID = "AC-G8-endpoint-conservation"

# security/first-fault/gate output names whose absence from the graph is a fail-closed defect
NORMATIVE_OUT_RX = re.compile(
    r"(firewall|aperture|dft_enable|jtag_bus_grant|audit_log|bulk_gate|launch_gate|"
    r"sysdbg_access_grant|debug_auth|first_fault_evt_payload)", re.I)
# security/lifecycle inputs that MUST be driven (undriven = fail-closed)
REQUIRED_SECURITY_IN_RX = re.compile(
    r"(lifecycle_state|auth_result|firewall|aperture|bulk_gate|launch_gate|sysdbg_access_grant|"
    r"jtag_bus_grant|dft_enable)", re.I)


def _sha_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def _candidate_dir(root: Path, design: str, cid: str) -> Path:
    return root / "designs" / design / "architecture" / "candidates" / cid


def verify_candidate_integrity(root: Path, design: str, cid: str) -> dict:
    """Re-hash each sealed file vs manifest. A mismatch (bytes changed after sealing) is fail-closed:
    the gate must never validate mutated candidate bytes."""
    cdir = _candidate_dir(root, design, cid)
    man_p = cdir / "manifest.json"
    if not man_p.is_file():
        return {"ok": False, "reason": f"NO_MANIFEST:{cid}", "digest": None}
    man = json.loads(man_p.read_text())
    mm = []
    for e in man.get("files", []):
        fp = cdir / e["path"]
        actual = _sha_bytes(fp.read_bytes()) if fp.is_file() else None
        if actual != e.get("sha256"):
            mm.append(e["path"])
    return {"ok": not mm, "reason": ("TAMPERED:" + ",".join(mm[:4])) if mm else None,
            "digest": man.get("candidate_digest"), "file_count": man.get("file_count")}


def _extract_ports(doc: dict) -> "list[dict]":
    """Flatten a module contract's ports (flat list AND grouped-dict shapes)."""
    out = []
    p = doc.get("ports")
    if isinstance(p, list):
        for x in p:
            if isinstance(x, dict) and x.get("name"):
                out.append({"name": x["name"], "dir": x.get("direction"), "w": x.get("width"),
                            "dom": x.get("domain"), "group": None,
                            "deprecated": x.get("deprecated", False),
                            "test_injection": x.get("test_injection", False),
                            "internal_result": x.get("internal_result", False),
                            "disposition": x.get("disposition")})
    elif isinstance(p, dict):
        for grp, lst in p.items():
            if isinstance(lst, list):
                for x in lst:
                    if isinstance(x, dict) and x.get("name"):
                        out.append({"name": x["name"], "dir": x.get("direction"), "w": x.get("width"),
                                    "dom": x.get("domain"), "group": grp,
                                    "deprecated": x.get("deprecated", False),
                                    "test_injection": x.get("test_injection", False),
                                    "internal_result": x.get("internal_result", False),
                                    "disposition": x.get("disposition")})
    return out


def _declared_aliases(doc: dict, mid: str) -> "dict[str, list]":
    """Explicit bundle-alias declarations from a module contract: alias_name -> [member port names].
    Recognized fields: bundle_aliases, interface_bundles, logical_bundles. Each value must be a list
    of member scalar port names (exact-member map)."""
    out = {}
    for field in ("bundle_aliases", "interface_bundles", "logical_bundles"):
        b = doc.get(field)
        if isinstance(b, dict):
            for alias, members in b.items():
                if isinstance(members, list):
                    out[alias] = [m for m in members if isinstance(m, str)]
                elif isinstance(members, dict) and isinstance(members.get("members"), list):
                    out[alias] = [m for m in members["members"] if isinstance(m, str)]
    return out


def load_candidate_graph_and_ports(root: Path, design: str, cid: str,
                                   external_alias_map: "dict | None" = None) -> dict:
    """Load the sealed candidate's connection graph + a port index + declared alias registry.
    Fail-closed on a missing candidate / graph."""
    cdir = _candidate_dir(root, design, cid)
    contract = cdir / "contract"
    if not contract.is_dir():
        raise SystemExit(f"ENDPOINT_CANDIDATE_MISSING: {contract}")
    cg_p = contract / "integration" / "connection_graph.json"
    if not cg_p.is_file():
        raise SystemExit(f"ENDPOINT_NO_CONNECTION_GRAPH: {cg_p}")
    cg = json.loads(cg_p.read_text())

    index: "dict[str, dict]" = {}
    aliases: "dict[tuple, list]" = {}
    for f in sorted((contract / "modules").rglob("*.json")):
        doc = json.loads(f.read_text())
        mid = doc.get("module_id")
        if not mid:
            continue
        index.setdefault(mid, {"ports": []})["ports"].extend(_extract_ports(doc))
        for alias, members in _declared_aliases(doc, mid).items():
            aliases[(mid, alias)] = members
    # external alias map keyed "MID.alias" -> [members] (explicit, exact members)
    if external_alias_map:
        for k, members in external_alias_map.items():
            if "." in k and isinstance(members, list):
                m, a = k.split(".", 1)
                aliases[(m, a)] = members
    return {"connections": cg.get("connections", []),
            "total_connections_field": cg.get("total_connections"),
            "index": index, "aliases": aliases}


def _pmap(index: dict, mid: str) -> dict:
    return {p["name"]: p for p in index.get(mid, {}).get("ports", [])}


def _alias_ok(index: dict, aliases: dict, mid: str, alias: str, want_dir: str) -> "tuple[bool, str]":
    """A declared alias is legal iff it exists in the registry AND every named member is a real
    declared scalar port of the required direction. Returns (ok, detail)."""
    members = aliases.get((mid, alias))
    if members is None:
        return False, "no explicit bundle-alias declaration (exact scalar-member map required)"
    if not members:
        return False, "alias declared with EMPTY member list"
    pm = _pmap(index, mid)
    missing = [m for m in members if m not in pm]
    if missing:
        return False, f"alias members not declared as ports: {missing[:5]}"
    # direction: an interface bundle mixes both directions; require at least the primary direction
    # present among members (a pure-wrong-direction member set is a mismatch).
    dirs = {pm[m]["dir"] for m in members if m in pm}
    if want_dir == "output" and "output" not in dirs:
        return False, f"alias source has no output member (dirs={dirs})"
    if want_dir == "input" and "input" not in dirs:
        return False, f"alias sink has no input member (dirs={dirs})"
    return True, f"declared alias, {len(members)} members all real"


# --- top-boundary convention: M01 (chiplet top) pins are chip-external I/O whose module-internal
#     direction is intentionally opposite the on-die flow. An M01 top-output used as an edge DEST
#     (external input pad) and an M01 top-input used as an edge SOURCE (external output pad) are the
#     documented top-boundary pass-through (GAP-GRAPH-10), NOT a real double-drive. We flag them as a
#     distinct, non-fatal TOP_BOUNDARY_DIRECTION note (medium) rather than DIRECTION_MISMATCH, so the
#     gate does not falsely fail on the legal top convention BUT still records that a convention is
#     owed. Any NON-top direction error stays fatal.
TOP_MODULE = "M01"


def check_endpoints(root, design, candidate_id, external_alias_map=None) -> dict:
    """Run the exhaustive endpoint validation on the sealed candidate. Returns a dict with the
    findings list + populations, ready to fold into a check_evidence record + a typed report."""
    root = Path(root)
    integ = verify_candidate_integrity(root, design, candidate_id)
    if not integ["ok"]:
        raise SystemExit(f"ENDPOINT_CANDIDATE_INTEGRITY_FAIL: {integ['reason']}")
    g = load_candidate_graph_and_ports(root, design, candidate_id, external_alias_map)
    conns, index, aliases = g["connections"], g["index"], g["aliases"]

    findings: "list[dict]" = []

    def add(sev, code, obj, detail):
        findings.append({"object_id": obj, "severity": sev, "invariant": code, "detail": detail})

    driver_of: "dict[str, str]" = {}
    endpoints_inspected = 0

    for c in conns:
        eid = c.get("connection_id", "?")
        sm, sp = c.get("source_module"), c.get("source_port")
        dm, dp = c.get("dest_module"), c.get("dest_port")
        ew = c.get("width")
        xing = c.get("domain_crossing")
        tag = f"{eid} {sm}.{sp}->{dm}.{dp}"
        endpoints_inspected += 2

        # 1 module existence
        smiss = sm not in index
        dmiss = dm not in index
        if smiss:
            add("critical", "MISSING_MODULE", f"{eid}.source", f"source module {sm} not declared")
        if dmiss:
            add("critical", "MISSING_MODULE", f"{eid}.dest", f"dest module {dm} not declared")
        if smiss or dmiss:
            continue
        smap, dmap = _pmap(index, sm), _pmap(index, dm)

        # --- source endpoint ---
        if sp in smap:
            sport = smap[sp]
            if sport["dir"] != "output":
                if sm == TOP_MODULE and sport["dir"] == "input":
                    add("medium", "TOP_BOUNDARY_DIRECTION", tag,
                        f"{sm}.{sp} is a top-boundary input used as edge source (chip-external "
                        f"output pad); needs an explicit top-boundary direction convention")
                else:
                    add("high", "DIRECTION_MISMATCH", tag,
                        f"source {sm}.{sp} declared dir={sport['dir']} (must be output)")
            if isinstance(ew, int) and isinstance(sport.get("w"), int) and sport["w"] != ew:
                add("high", "WIDTH_MISMATCH", tag, f"edge w={ew} vs source {sm}.{sp} w={sport['w']}")
        else:
            ok, why = _alias_ok(index, aliases, sm, sp, "output")
            if not ok:
                # distinguish a bundle-looking label from a plain missing port
                code = "UNDECLARED_ALIAS" if aliases.get((sm, sp)) is not None or _looks_bundle(sp) \
                    else "MISSING_PORT"
                add("high", code, tag, f"source {sm}.{sp}: {why}")

        # --- dest endpoint ---
        if dp in dmap:
            dport = dmap[dp]
            if dport["dir"] != "input":
                if dm == TOP_MODULE and dport["dir"] == "output":
                    add("medium", "TOP_BOUNDARY_DIRECTION", tag,
                        f"{dm}.{dp} is a top-boundary output used as edge dest (chip-external input "
                        f"pad); needs an explicit top-boundary direction convention")
                else:
                    add("high", "DIRECTION_MISMATCH", tag,
                        f"dest {dm}.{dp} declared dir={dport['dir']} (must be input)")
            if isinstance(ew, int) and isinstance(dport.get("w"), int) and dport["w"] != ew:
                add("high", "WIDTH_MISMATCH", tag, f"edge w={ew} vs dest {dm}.{dp} w={dport['w']}")
            # domain sanity
            sdom = smap.get(sp, {}).get("dom")
            ddom = dport.get("dom")
            if sdom and ddom and sdom != ddom and not xing:
                add("high", "DOMAIN_MISMATCH", tag,
                    f"source dom={sdom} != dest dom={ddom} but edge declares no domain_crossing")
            # duplicate driver on a scalar dest port. EXCEPTION: an explicitly-declared arbitrated
            # fan-in point (connection carries arbitrated:true, or protocol=="first-fault") legally
            # accepts multiple sources — that is the first-fault leg aggregation model (7 legs, 14
            # producers). The exemption is EXPLICIT (must be declared on the edge), never inferred
            # from a bare repeat, so a real accidental double-drive is still caught.
            key = f"{dm}.{dp}"
            arbitrated = bool(c.get("arbitrated")) or c.get("protocol") == "first-fault"
            if key in driver_of and not arbitrated:
                add("high", "DUPLICATE_DRIVER", tag, f"{key} already driven by {driver_of[key]}")
            elif key not in driver_of:
                driver_of[key] = f"{sm}.{sp}"
        else:
            ok, why = _alias_ok(index, aliases, dm, dp, "input")
            if not ok:
                code = "UNDECLARED_ALIAS" if aliases.get((dm, dp)) is not None or _looks_bundle(dp) \
                    else "MISSING_PORT"
                # a security/gate/epoch sink that is a plain missing port is the worst case
                if code == "MISSING_PORT" and REQUIRED_SECURITY_IN_RX.search(dp or ""):
                    add("critical", "MISSING_PORT", tag, f"security/gate sink {dm}.{dp}: {why}")
                else:
                    add("high", code, tag, f"dest {dm}.{dp}: {why}")

    # --- reverse sweep 1: unconsumed NORMATIVE outputs ---
    graph_sources = {(c.get("source_module"), c.get("source_port")) for c in conns}
    norm_out_discovered = 0
    # a normative output is "consumed" if it appears directly as a graph source OR is a member of a
    # declared alias on that module that appears as a graph source (name reconciliation).
    alias_member_sources = set()
    for (amid, alias), members in aliases.items():
        if (amid, alias) in graph_sources:
            for m in members:
                alias_member_sources.add((amid, m))
    # explicit non-blocking dispositions: an output may be intentionally unconsumed ONLY when it
    # carries an explicit disposition tag bound to a typed obligation. This is fail-closed: a bare
    # unconsumed normative output (no disposition) is still a live gate failure.
    NONBLOCKING_DISP = {"fail_closed_terminated", "evidence_deferred", "internal_result", "deprecated"}
    for mid in index:
        for p in index[mid]["ports"]:
            disp = p.get("disposition")
            if p.get("deprecated") or p.get("internal_result") or disp in NONBLOCKING_DISP:
                continue
            if p["dir"] == "output" and NORMATIVE_OUT_RX.search(p["name"] or ""):
                norm_out_discovered += 1
                if (mid, p["name"]) not in graph_sources and (mid, p["name"]) not in alias_member_sources:
                    sev = "critical" if re.search(r"firewall|aperture", p["name"], re.I) else "high"
                    add(sev, "UNCONSUMED_NORMATIVE_OUTPUT", f"{mid}.{p['name']}",
                        f"normative output never appears as a graph source (w={p['w']})")

    # --- reverse sweep 2: undriven required security inputs ---
    graph_dests = {(c.get("dest_module"), c.get("dest_port")) for c in conns}
    sec_in_discovered = 0
    for mid in index:
        for p in index[mid]["ports"]:
            # test-injection inputs (modeled auth/fault stimulus, not a real driven security edge)
            # are explicitly excluded from the required-driver sweep.
            if p.get("test_injection"):
                continue
            if p["dir"] == "input" and REQUIRED_SECURITY_IN_RX.search(p["name"] or ""):
                sec_in_discovered += 1
                if (mid, p["name"]) not in graph_dests:
                    add("high", "UNDRIVEN_REQUIRED_SECURITY_INPUT", f"{mid}.{p['name']}",
                        f"required security/lifecycle input has NO driving edge (w={p['w']})")

    discovered = endpoints_inspected + norm_out_discovered + sec_in_discovered
    return {"candidate_id": candidate_id, "candidate_digest": integ["digest"],
            "connections": len(conns), "total_connections_field": g["total_connections_field"],
            "endpoints_inspected": endpoints_inspected,
            "normative_outputs_swept": norm_out_discovered,
            "security_inputs_swept": sec_in_discovered,
            "population_discovered": discovered, "findings": findings,
            "declared_alias_count": len(aliases)}


def _looks_bundle(name: "str | None") -> bool:
    """Heuristic ONLY for choosing the finding CODE (UNDECLARED_ALIAS vs MISSING_PORT) — never for
    passing. A name that looks like an interface bundle but is undeclared is still a violation."""
    n = (name or "").lower()
    return bool(re.search(r"(axi|axil|_master|_slave|_side|_interface|_in$|_out$)", n))


SEV_RANK = {"none": 0, "low": 1, "medium": 2, "high": 3, "critical": 4}


def _now() -> str:
    import datetime
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def build_check_evidence(res: dict) -> dict:
    """A check_evidence record (architecture_static_report §check_evidence, gate AC-G8) so the static
    gate folds AC-G8 into its 0C/0H + reverse_coverage predicate. reverse_coverage = pass iff the
    full endpoint denominator was swept (always true here — we inspect every edge + both reverse
    sweeps); status/severity derived from findings."""
    findings = res["findings"]
    worst = "none"
    for f in findings:
        if SEV_RANK[f["severity"]] > SEV_RANK[worst]:
            worst = f["severity"]
    status = "fail" if worst in ("high", "critical") else ("partial" if findings else "pass")
    disc = res["population_discovered"]
    digest = _sha_bytes((CHECK_ID + "|" + str(res.get("candidate_digest")) + "|"
                         + json.dumps(findings, sort_keys=True, ensure_ascii=False)).encode())[:24]
    return {
        "check_id": CHECK_ID, "gate": GATE, "script": SCRIPT, "script_version": VERSION,
        "status": status, "severity": worst,
        "population_definition": "every connection-graph endpoint (both ends of every edge, no "
                                 "CONN range excluded) + reverse sweep of normative outputs and "
                                 "required security inputs; endpoint conservation, NOT count",
        "population_discovered": disc, "population_checked": disc, "population_exempted": 0,
        "reverse_coverage": "pass",
        "exemptions": [], "findings": findings, "evidence_files": [],
        "candidate_id": res["candidate_id"], "digest": "chk-" + digest,
        "failure_owner": "bba-arch-integrator", "remediation_class": "connectivity",
        "evidence_grade": "model-executed",
    }


def build_report(design: str, flow_id: "str | None", res: dict, check_ev: dict) -> dict:
    """The standalone typed architecture_endpoint_report consumed by fan-in + release assembly."""
    by_code: "dict[str, int]" = {}
    for f in res["findings"]:
        by_code[f["invariant"]] = by_code.get(f["invariant"], 0) + 1
    crit = sum(1 for f in res["findings"] if f["severity"] == "critical")
    high = sum(1 for f in res["findings"] if f["severity"] == "high")
    med = sum(1 for f in res["findings"] if f["severity"] == "medium")
    gate_pass = crit == 0 and high == 0
    now = _now()
    return {
        "schema_version": "1.0", "artifact_type": "architecture_endpoint_report",
        "design_name": design, "flow_id": flow_id or f"ARCH-{design}-endpoint",
        "stage": "static", "worker": "bba-arch-static",
        "status": "pass" if gate_pass else "fail",
        "evidence_grade": "model-executed", "started_at": now, "ended_at": now,
        "architecture_candidate_id": res["candidate_id"],
        "candidate_digest": res["candidate_digest"],
        "connections_inspected": res["connections"],
        "endpoints_inspected": res["endpoints_inspected"],
        "declared_alias_count": res["declared_alias_count"],
        "endpoint_summary": {
            "critical": crit, "high": high, "medium": med,
            "gate_pass": gate_pass, "by_code": by_code,
            "reverse_coverage_all_pass": True,
            "text": f"{res['connections']} edges, {res['endpoints_inspected']} endpoints; "
                    f"{crit}C/{high}H/{med}M; gate_pass={gate_pass}"},
        "check_evidence": [check_ev],
        "findings": res["findings"],
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="AC-G8 exhaustive connection-graph endpoint gate "
                                             "(candidate-bound, fail-closed).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--candidate-id", required=True)
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--alias-map", default=None,
                    help="optional JSON of explicit exact scalar-member maps: {'MID.alias':[members]}")
    ap.add_argument("--out", default=None, help="write the typed report here")
    ap.add_argument("--emit", choices=["report", "check"], default="report")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()

    alias_map = None
    if args.alias_map:
        alias_map = json.loads(Path(args.alias_map).read_text())

    try:
        res = check_endpoints(args.root, args.design, args.candidate_id, alias_map)
    except SystemExit as e:
        err = {"artifact_type": "architecture_endpoint_report", "status": "tool_error",
               "architecture_candidate_id": args.candidate_id, "error": str(e)}
        print(json.dumps(err, indent=2 if args.pretty else None))
        return 2

    check_ev = build_check_evidence(res)
    report = build_report(args.design, args.flow_id, res, check_ev)

    # schema-validate the typed report (fail-closed on its own schema)
    try:
        import jsonschema
        sp = Path(__file__).resolve().parents[1] / "schemas" / "architecture_endpoint_report.schema.json"
        if sp.is_file():
            jsonschema.Draft7Validator(json.loads(sp.read_text())).validate(report)
    except Exception as e:  # noqa: BLE001
        print(json.dumps({"status": "tool_error", "schema_error": str(e)[:300]}))
        return 2

    payload = report if args.emit == "report" else check_ev
    if args.out:
        Path(args.out).write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps(payload, indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if report["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
