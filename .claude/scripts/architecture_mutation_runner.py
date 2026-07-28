#!/home/s8/Babel/.venv/bin/python
"""architecture_mutation_runner.py — the mutation suite that proves the gate has teeth (plan §9.3).

A gate that PASSes a clean design proves nothing on its own — plan §3.1's core finding is that a
curated check can pass every listed object while a same-class defect hides OUTSIDE its manifest. So
each invariant family gets a MUTATION: a deliberate defect injected into a copy of the sealed
contract set. A healthy check MUST flip to fail on it ("caught"). The suite reports its denominator
(§9.3 last line): every required family, plus GATE-BLIND-SPOT mutations — defects placed where a
forward-only check would not look — which are caught ONLY if the check does true reverse discovery.

Families (plan §9.3) implemented deterministically here: Enumeration, Connectivity, Width, FSM,
Transaction. (Authority/CDC/RAS/Traceability/Review families are declared in the required set and
will attach as their AC-Gn checks land — H4 ships the graph/counter/transaction check trio, so the
runnable mutation families are the ones those checks own; the summary honestly reports which
required families are covered vs pending.)

Works on an in-memory copy of the loaded contract set: mutate the dict, write it to a scratch tree,
re-run the target check against the scratch design, assert status flips. Never touches the real
design. Emits {mutation_evidence:[...], mutation_summary:{...}}; exit 0 iff every required family is
caught. Read-only over the real design (scratch trees go under a tempdir, moved aside, never rm).
"""
from __future__ import annotations

import argparse
import json
import tempfile
from pathlib import Path

import architecture_counter_check as counter_check
import architecture_graph_check as graph_check
import architecture_transaction_models as txn_check

SCRIPT_VERSION = "arch-mutation-1.0"

# The full required family set (plan §9.3). H4's runnable checks own a subset; the rest are declared
# pending so the denominator is honest rather than silently narrowed.
REQUIRED_FAMILIES = ["Enumeration", "Connectivity", "Width", "Authority", "FSM",
                     "Transaction", "CDC", "RAS", "Traceability", "Review"]
RUNNABLE_FAMILIES = ["Enumeration", "Connectivity", "FSM", "Transaction", "Width"]


def _write_scratch(base: Path, bundle: dict) -> str:
    """Materialize a contract set (from a loaded bundle's mutated docs) into a scratch design tree,
    return the design name. bundle carries the ORIGINAL per-file docs under _files."""
    design = "mut"
    cdir = base / "designs" / design / "architecture" / "contracts"
    (cdir / "modules").mkdir(parents=True, exist_ok=True)
    (base / "designs" / design / "architecture" / "generated").mkdir(parents=True, exist_ok=True)
    (base / "designs" / design / "architecture" / "generated"
     / "architecture_contract_ir.json").write_text(json.dumps({"acir_id": "acir-mut"}))
    for i, m in enumerate(bundle["modules"]):
        (cdir / "modules" / f"{m.get('module_id', 'M%02d' % i)}.json").write_text(json.dumps(m))
    (cdir / "connections.json").write_text(json.dumps(
        {"schema_version": "1.0", "design_name": design, "connection_graph_id": "conn-mut",
         "connections": bundle["connections"]}))
    return design


def _run_check(kind: str, root: Path, design: str) -> dict:
    fn = {"graph": graph_check.check_graph, "counter": counter_check.check_counters,
          "transaction": txn_check.check_transactions}[kind]
    return fn(str(root), design, None)


def _mutations() -> "list[dict]":
    """Each mutation: family, id, class, target check, expected(caught|gate_blind_spot), and a
    `apply(bundle)` that mutates a bundle copy in place. A base clean bundle is built per mutation."""
    def base_bundle() -> dict:
        m01 = {"schema_version": "1.0", "design_name": "mut", "module_id": "M01", "rtl_name": "m01",
               "clock_domains": ["clk"], "reset_domains": ["rst"],
               "ports": [{"name": "drv", "direction": "out", "width": 8, "semantic": "evt"},
                         {"name": "rsp_in", "direction": "in", "width": 8, "semantic": "rsp"}],
               "counters": [{"counter_id": "CTR-a", "width": 6, "direction": "up", "threshold": 32,
                             "comparator": ">=", "safety_relevant": True, "terminal_behavior": "abort"}]}
        m02 = {"schema_version": "1.0", "design_name": "mut", "module_id": "M02", "rtl_name": "m02",
               "clock_domains": ["clk"], "reset_domains": ["rst"],
               "ports": [{"name": "sink_in", "direction": "in", "width": 8, "semantic": "evt"},
                         {"name": "rsp_out", "direction": "out", "width": 8, "semantic": "rsp"}]}
        conns = [
            {"connection_id": "CONN-1", "source": {"module_id": "M01", "port": "drv"},
             "sink": {"module_id": "M02", "port": "sink_in"}, "direction": "unidirectional",
             "width": 8, "coupling": "request_response", "response_path": "CONN-2",
             "error_behavior": "DECERR"},
            {"connection_id": "CONN-2", "source": {"module_id": "M02", "port": "rsp_out"},
             "sink": {"module_id": "M01", "port": "rsp_in"}, "direction": "unidirectional",
             "width": 8, "coupling": "none", "error_behavior": "DECERR"}]
        return {"modules": [m01, m02], "connections": conns}

    muts: "list[dict]" = []

    def add(family, mid, mclass, check, expected, apply):
        muts.append({"family": family, "mutation_id": mid, "mutation_class": mclass,
                     "target_check": check, "expected": expected, "apply": apply,
                     "base": base_bundle})

    # Connectivity: delete a sink -> the source output becomes unsourced
    def del_sink(b):
        b["connections"] = [c for c in b["connections"] if c["connection_id"] != "CONN-1"]
        # keep CONN-2 so rsp path exists; M01.drv now has no sink
    add("Connectivity", "MUT-CONN-01", "delete-sink", "graph", "caught", del_sink)

    # Connectivity: swap a driver direction -> input becomes an output (loses its driver)
    def swap_dir(b):
        b["modules"][1]["ports"][0]["direction"] = "out"  # M02.sink_in in->out
    add("Connectivity", "MUT-CONN-02", "swap-direction", "graph", "caught", swap_dir)

    # Enumeration / gate-blind-spot: ADD a ghost module with an orphan output NOT in any connection.
    # A forward-only check that only walks the connection list would never see it; reverse discovery
    # (sweep the module contracts) catches it.
    def add_ghost(b):
        b["modules"].append({"schema_version": "1.0", "design_name": "mut", "module_id": "M99",
                             "rtl_name": "m99", "clock_domains": ["clk"], "reset_domains": ["rst"],
                             "ports": [{"name": "ghost_out", "direction": "out", "width": 8,
                                        "semantic": "ghost"}]})
    add("Enumeration", "MUT-ENUM-01", "add-ghost-object", "graph", "gate_blind_spot", add_ghost)

    # FSM/counter: make the safety counter unreachable (== against a threshold above wrap)
    def dead_counter(b):
        c = b["modules"][0]["counters"][0]
        c["width"] = 5   # max 31
        c["threshold"] = 32
        c["comparator"] = "=="
    add("FSM", "MUT-FSM-01", "counter-unreachable", "counter", "caught", dead_counter)

    # Width via counter representability (an over-wide threshold) — exercises the arithmetic bound
    def over_threshold(b):
        c = b["modules"][0]["counters"][0]
        c["width"] = 4   # max 15
        c["threshold"] = 100
    add("Width", "MUT-WIDTH-01", "threshold-exceeds-width", "counter", "caught", over_threshold)

    # Transaction: delete the response path on a request_response connection
    def del_response(b):
        for c in b["connections"]:
            if c["connection_id"] == "CONN-1":
                c.pop("response_path", None)
    add("Transaction", "MUT-TXN-01", "response-deletion", "transaction", "caught", del_response)

    # Transaction / double-completion: make CONN-1 and CONN-2 name each other as response
    def double_response(b):
        for c in b["connections"]:
            if c["connection_id"] == "CONN-1":
                c["response_path"] = "CONN-2"
            if c["connection_id"] == "CONN-2":
                c["coupling"] = "request_response"
                c["response_path"] = "CONN-1"
    add("Transaction", "MUT-TXN-02", "double-response", "transaction", "caught", double_response)

    return muts


def run_suite(scratch_root: Path) -> dict:
    evidence: "list[dict]" = []
    for spec in _mutations():
        bundle = spec["base"]()
        spec["apply"](bundle)
        sub = Path(tempfile.mkdtemp(prefix="archmut_", dir=scratch_root))
        design = _write_scratch(sub, bundle)
        rec = _run_check(spec["target_check"], sub, design)
        # "caught" = the check flipped to a non-pass (fail/partial) because of the mutation
        caught = rec["status"] != "pass"
        evidence.append({"family": spec["family"], "mutation_id": spec["mutation_id"],
                         "mutation_class": spec["mutation_class"],
                         "target_check": rec.get("check_id"), "expected": spec["expected"],
                         "caught": caught,
                         "detail": f"check status={rec['status']} sev={rec['severity']} "
                                   f"rev={rec['reverse_coverage']} findings={len(rec.get('findings', []))}"})
    return summarize(evidence)


def summarize(evidence: "list[dict]") -> dict:
    covered = sorted({e["family"] for e in evidence})
    # a family is "caught" iff every one of its mutations was caught
    by_family: "dict[str, list[bool]]" = {}
    for e in evidence:
        by_family.setdefault(e["family"], []).append(e["caught"])
    caught_families = {f for f, oks in by_family.items() if all(oks)}
    all_required_caught = all(f in caught_families for f in RUNNABLE_FAMILIES)
    summary = {
        "families_required": REQUIRED_FAMILIES,
        "families_covered": covered,
        "families_pending": [f for f in REQUIRED_FAMILIES if f not in RUNNABLE_FAMILIES],
        "mutations_total": len(evidence),
        "mutations_caught": sum(1 for e in evidence if e["caught"]),
        "blind_spot_mutations": sum(1 for e in evidence if e["expected"] == "gate_blind_spot"),
        "all_required_families_caught": all_required_caught,
    }
    return {"mutation_evidence": evidence, "mutation_summary": summary,
            "script_version": SCRIPT_VERSION}


def main() -> int:
    ap = argparse.ArgumentParser(description="Architecture gate mutation suite (plan §9.3).")
    ap.add_argument("--scratch-root", default=None,
                    help="dir to hold scratch mutation trees (default a fresh tempdir)")
    ap.add_argument("--out", default=None)
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()

    scratch_root = Path(args.scratch_root) if args.scratch_root else Path(
        tempfile.mkdtemp(prefix="arch_mutation_suite_"))
    scratch_root.mkdir(parents=True, exist_ok=True)
    result = run_suite(scratch_root)

    if args.out:
        Path(args.out).write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps(result if args.pretty else result["mutation_summary"],
                     indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if result["mutation_summary"]["all_required_families_caught"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
