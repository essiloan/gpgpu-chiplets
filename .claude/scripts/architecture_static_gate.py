#!/home/s8/Babel/.venv/bin/python
"""architecture_static_gate.py — AC-G aggregating static gate (plan §9.1, §9.2).

Runs the deterministic architecture checks against a sealed candidate, collects each check's
machine-judgeable record (with its population denominator + reverse_coverage), and assembles
designs/<name>/architecture/reports/architecture_static_report.json (schema
architecture_static_report.schema.json, inlining the stage envelope).

The TOTAL-PASS predicate (plan §9.2) — `high<=2` is RETIRED:
    all checks status == pass
    AND critical == 0 AND high == 0
    AND reverse_coverage == pass on every applicable check
    AND no unknown / partial / tool_error
    AND candidate identity consistent (every check bound to the same candidate_id)

evidence_grade is the MIN rung over the contributing checks (never averaged, never upgraded); a run
that never executed the mutation suite caps below mutation-demonstrated. Read-only over the design:
the gate writes ONLY its own report (a WORKER_AREA path), never a contract.

Exit 0 iff gate_pass. Invoked by the bba-arch-static worker via $BB_CAD_PYTHON.
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
from pathlib import Path

import architecture_counter_check as counter_check
import architecture_graph_check as graph_check
import architecture_transaction_models as txn_check

try:
    import jsonschema
except ImportError:  # pragma: no cover - jsonschema is a harness dependency
    jsonschema = None

SCRIPT_VERSION = "arch-static-gate-1.0"
GRADE_ORDER = ["inventory-only", "parsed-structural", "cross-authority-consistent",
               "model-executed", "mutation-demonstrated", "independently-reviewed"]


def _now() -> str:
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _harness_root() -> Path:
    here = Path(__file__).resolve()
    for parent in here.parents:
        if (parent / ".claude" / "schemas").is_dir():
            return parent / ".claude"
        if parent.name == ".claude" and (parent / "schemas").is_dir():
            return parent
    return here.parents[1]


def _min_grade(grades: "list[str]") -> str:
    idx = [GRADE_ORDER.index(g) for g in grades if g in GRADE_ORDER]
    return GRADE_ORDER[min(idx)] if idx else "inventory-only"


def _endpoint_check_record(root: str, design: str, candidate_id: "str | None") -> dict:
    """Run the candidate-bound AC-G8 endpoint conservation check and return its check_evidence
    record. Requires a candidate_id (it reads the SEALED candidate's own graph + module ports)."""
    import architecture_endpoint_check as ep
    res = ep.check_endpoints(root, design, candidate_id)
    return ep.build_check_evidence(res)


def _sealed_candidate_exists(root: str, design: str, candidate_id: "str | None") -> bool:
    if not candidate_id:
        return False
    p = (Path(root) / "designs" / design / "architecture" / "candidates" / candidate_id
         / "contract" / "integration" / "connection_graph.json")
    return p.is_file()


def run_checks(root: str, design: str, candidate_id: "str | None") -> "list[dict]":
    """Run every deterministic check and return their check_evidence records. A check that raises a
    fail-closed SystemExit becomes a tool_error record (never silently dropped)."""
    records: "list[dict]" = []
    runners = [
        ("AC-G5-connectivity", graph_check.check_graph),
        ("AC-G7-counter-bounds", counter_check.check_counters),
        ("AC-G6-transaction", txn_check.check_transactions),
    ]
    # AC-G8 endpoint conservation is candidate-BOUND: it reads the SEALED candidate's own connection
    # graph + module ports. It engages only when that sealed graph exists. NOTE: this is NOT the
    # enforcement point — AC-G8 is MANDATORY at FAN-IN (validate_architecture_fanin
    # endpoint_gate_present_and_pass), which cannot be skipped by omitting the artifact. Here it is
    # an additional in-gate check for a fully-sealed candidate.
    if _sealed_candidate_exists(root, design, candidate_id):
        runners.append(("AC-G8-endpoint-conservation", _endpoint_check_record))
    for check_id, fn in runners:
        try:
            records.append(fn(root, design, candidate_id))
        except SystemExit as e:
            records.append({
                "check_id": check_id, "gate": check_id.split("-")[0] + "-" + check_id.split("-")[1],
                "script": None, "script_version": None, "status": "tool_error", "severity": "high",
                "population_definition": "n/a (loader failed)", "population_discovered": 0,
                "population_checked": 0, "population_exempted": 0, "reverse_coverage": "fail",
                "exemptions": [], "findings": [{"object_id": check_id, "severity": "high",
                    "invariant": "check ran to completion", "detail": str(e),
                    "evidence_pointer": None}], "evidence_files": [], "candidate_id": candidate_id,
                "digest": None, "failure_owner": "bba-arch-static",
                "remediation_class": "tool", "evidence_grade": "inventory-only"})
    return records


def build_gate_summary(records: "list[dict]", candidate_id: "str | None",
                       mutation_summary: "dict | None") -> dict:
    sev_count = {"critical": 0, "high": 0, "medium": 0, "low": 0}
    for r in records:
        for f in r.get("findings", []):
            s = f.get("severity")
            if s in sev_count:
                sev_count[s] += 1
    checks_passed = sum(1 for r in records if r["status"] == "pass")
    applicable = [r for r in records if r["reverse_coverage"] != "not_applicable"]
    reverse_all = all(r["reverse_coverage"] == "pass" for r in applicable)
    bad_status = any(r["status"] in ("unknown", "partial", "tool_error", "not_run")
                     for r in records)
    # candidate identity consistent: every check that recorded a candidate_id agrees with the gate's
    seen = {r.get("candidate_id") for r in records if r.get("candidate_id")}
    identity_ok = len(seen) <= 1 and (not seen or candidate_id in seen or candidate_id is None)

    mutation_ok = True
    if mutation_summary is not None:
        mutation_ok = bool(mutation_summary.get("all_required_families_caught"))

    gate_pass = (
        all(r["status"] == "pass" for r in records)
        and sev_count["critical"] == 0 and sev_count["high"] == 0
        and reverse_all and not bad_status and identity_ok and mutation_ok
    )
    return {
        "checks_total": len(records), "checks_passed": checks_passed,
        "critical": sev_count["critical"], "high": sev_count["high"],
        "medium": sev_count["medium"], "low": sev_count["low"],
        "reverse_coverage_all_pass": reverse_all,
        "has_unknown_partial_toolerror": bad_status,
        "candidate_identity_consistent": identity_ok,
        "gate_pass": gate_pass,
        "text": f"{checks_passed}/{len(records)} checks pass; "
                f"{sev_count['critical']}C/{sev_count['high']}H; "
                f"reverse_coverage={'pass' if reverse_all else 'fail'}; "
                f"gate_pass={gate_pass}",
    }


def assemble_report(root: str, design: str, candidate_id: "str | None",
                    flow_id: "str | None", records: "list[dict]",
                    mutation_evidence: "list[dict] | None",
                    mutation_summary: "dict | None") -> dict:
    grades = [r.get("evidence_grade") for r in records if r.get("evidence_grade")]
    # mutation-demonstrated is only reachable if the mutation suite actually ran & caught its families
    measured_grade = _min_grade(grades) if grades else "inventory-only"
    if mutation_summary and mutation_summary.get("all_required_families_caught"):
        # the checks themselves are model-executed; the mutation suite lifts to mutation-demonstrated
        if GRADE_ORDER.index(measured_grade) >= GRADE_ORDER.index("model-executed"):
            measured_grade = "mutation-demonstrated"
    summary = build_gate_summary(records, candidate_id, mutation_summary)
    overall = "pass" if summary["gate_pass"] else "fail"
    if summary["has_unknown_partial_toolerror"]:
        overall = "tool_error" if any(r["status"] == "tool_error" for r in records) else "partial"

    now = _now()
    report = {
        "schema_version": "1.0", "artifact_type": "architecture_static_report",
        "design_name": design, "flow_id": flow_id or f"ARCH-{design}-static",
        "stage": "static", "worker": "bba-arch-static", "status": overall,
        "evidence_grade": measured_grade, "started_at": now, "ended_at": now,
        "architecture_candidate_id": candidate_id,
        "check_evidence": records, "gate_summary": summary,
    }
    if mutation_evidence is not None:
        report["mutation_evidence"] = mutation_evidence
    if mutation_summary is not None:
        report["mutation_summary"] = mutation_summary
    return report


def _validate(report: dict) -> "list[str]":
    if jsonschema is None:
        return []
    schema_path = _harness_root() / "schemas" / "architecture_static_report.schema.json"
    schema = json.loads(schema_path.read_text())
    v = jsonschema.Draft7Validator(schema)
    return [f"{list(e.path)}: {e.message}" for e in v.iter_errors(report)]


def main() -> int:
    ap = argparse.ArgumentParser(description="AC-G architecture static gate (aggregating).")
    ap.add_argument("--root", default=".")
    ap.add_argument("--design", required=True)
    ap.add_argument("--candidate-id", default=None)
    ap.add_argument("--flow-id", default=None)
    ap.add_argument("--mutation-report", default=None,
                    help="optional path to an architecture_mutation_runner.py JSON output to fold in")
    ap.add_argument("--out", default=None, help="report path (default reports/architecture_static_report.json)")
    ap.add_argument("--no-write", action="store_true", help="print the report, do not write it")
    ap.add_argument("--pretty", action="store_true")
    args = ap.parse_args()

    records = run_checks(args.root, args.design, args.candidate_id)

    mutation_evidence = None
    mutation_summary = None
    if args.mutation_report:
        mrep = json.loads(Path(args.mutation_report).read_text())
        mutation_evidence = mrep.get("mutation_evidence")
        mutation_summary = mrep.get("mutation_summary")

    report = assemble_report(args.root, args.design, args.candidate_id, args.flow_id,
                             records, mutation_evidence, mutation_summary)
    errors = _validate(report)
    if errors:
        print(json.dumps({"status": "tool_error", "schema_errors": errors[:10]}, indent=2))
        return 2

    if not args.no_write:
        out = Path(args.out) if args.out else (
            Path(args.root) / "designs" / args.design / "architecture" / "reports"
            / "architecture_static_report.json")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
        report.setdefault("outputs", []).append(
            {"path": str(out), "sha256": hashlib.sha256(out.read_bytes()).hexdigest()})

    print(json.dumps(report if args.pretty else report["gate_summary"],
                     indent=2 if args.pretty else None, ensure_ascii=False))
    return 0 if report["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
