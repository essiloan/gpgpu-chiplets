#!/home/s8/Babel/.venv/bin/python
"""architecture_graph_check.py — AC-G05/G06 port/connection conservation with reverse coverage.

Plan §8.4 (last line) + §9.1: the connection graph is checked BIDIRECTIONALLY — every module INPUT
must have a legal driver and every module OUTPUT must have a legal sink; an output with no sink and
an input with no driver are equally defects. Crucially (plan §3.1) the check is REVERSE-DISCOVERY:
the denominator is every non-optional port discovered by sweeping the module contracts themselves,
NOT a curated connection manifest — so a port that simply never appears in the connection graph is
caught, not silently outside the population.

Emits a single machine-judgeable check_evidence record (architecture_static_report §check_evidence)
to stdout as JSON, exit 0 iff the check's status is pass. Read-only: never edits a contract.
"""
from __future__ import annotations

import argparse
import json

import architecture_check_common as cc

SCRIPT = "architecture_graph_check.py"
VERSION = "arch-graph-1.0"


def check_graph(root: str, design: str, candidate_id: "str | None") -> dict:
    bundle = cc.load_contract_set(root, design)
    modules = bundle["modules"]
    connections = bundle["connections"]

    # Build the driver/sink incidence from the connection graph. A connection's source drives its
    # sink; both endpoints are (module_id, port) pairs.
    driven_ports: "set[str]" = set()   # ports that appear as a connection SINK  (have a driver)
    sourced_ports: "set[str]" = set()  # ports that appear as a connection SOURCE (have a sink)
    for c in connections:
        src, snk = c.get("source") or {}, c.get("sink") or {}
        if src.get("module_id") and src.get("port"):
            sourced_ports.add(f"{src['module_id']}::{src['port']}")
        if snk.get("module_id") and snk.get("port"):
            driven_ports.add(f"{snk['module_id']}::{snk['port']}")
        # a bidirectional connection carries data both ways: each endpoint both drives and is driven
        if c.get("direction") == "bidirectional":
            if src.get("module_id") and src.get("port"):
                driven_ports.add(f"{src['module_id']}::{src['port']}")
            if snk.get("module_id") and snk.get("port"):
                sourced_ports.add(f"{snk['module_id']}::{snk['port']}")

    findings: "list[dict]" = []
    exemptions: "list[dict]" = []
    discovered = 0
    checked = 0

    for m in modules:
        mid = m.get("module_id", "?")
        for port in m.get("ports", []):
            name = port.get("name")
            direction = port.get("direction")
            if not name or direction == "inout":
                # inout endpoints are conservation-neutral (bidirectional analog/bus) — declared out
                continue
            key = f"{mid}::{name}"
            if port.get("optional"):
                exemptions.append({"object_id": key, "reason": "port.optional=true",
                                   "authorized_by": None})
                continue
            discovered += 1
            checked += 1
            if direction == "in":
                if key not in driven_ports:
                    findings.append({
                        "object_id": key, "severity": "high",
                        "invariant": "every module input has a legal driver (connection sink)",
                        "detail": f"input {key} ({port.get('semantic')}) has no driver in the connection graph",
                        "evidence_pointer": f"contracts/modules/{mid}#ports/{name}"})
            elif direction == "out":
                if key not in sourced_ports:
                    findings.append({
                        "object_id": key, "severity": "high",
                        "invariant": "every module output has a legal sink (connection source)",
                        "detail": f"output {key} ({port.get('semantic')}) has no sink in the connection graph",
                        "evidence_pointer": f"contracts/modules/{mid}#ports/{name}"})

    # reverse discovery of the connection endpoints themselves: every graph endpoint must resolve to
    # a real module port (a dangling endpoint would have failed ACIR build, but re-prove here so the
    # graph check owns its own denominator rather than trusting an upstream pass).
    real_ports = {f"{m.get('module_id')}::{p.get('name')}"
                  for m in modules for p in m.get("ports", []) if p.get("name")}
    for c in connections:
        cid = c.get("connection_id", "?")
        for end in ("source", "sink"):
            ep = c.get(end) or {}
            if ep.get("module_id") and ep.get("port"):
                k = f"{ep['module_id']}::{ep['port']}"
                if k not in real_ports:
                    findings.append({
                        "object_id": f"{cid}.{end}", "severity": "critical",
                        "invariant": "every connection endpoint resolves to a real module port",
                        "detail": f"connection {cid}.{end} references non-existent port {k}",
                        "evidence_pointer": f"contracts/connections#{cid}"})

    return cc.make_check_record(
        "AC-G5-connectivity", "AC-G5", script=SCRIPT, script_version=VERSION,
        population_definition="every non-optional, non-inout module port discovered by a reverse "
                              "sweep of the module contracts (driver for inputs, sink for outputs)",
        discovered=discovered, checked=checked, findings=findings, exemptions=exemptions,
        candidate_id=candidate_id, failure_owner="bba-arch-integrator",
        remediation_class="connectivity", inputs_digest=bundle.get("acir_id") or "")


def main() -> int:
    ap = argparse.ArgumentParser(description="AC-G05/G06 port/connection conservation check.")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--candidate-id", default=None)
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()
    try:
        rec = check_graph(args.root, args.design, args.candidate_id)
    except SystemExit as e:
        print(json.dumps({"check_id": "AC-G5-connectivity", "status": "tool_error",
                          "error": str(e)}))
        return 1
    print(json.dumps(rec, indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if rec["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
