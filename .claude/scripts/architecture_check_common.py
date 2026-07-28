#!/home/s8/Babel/.venv/bin/python
"""architecture_check_common.py — shared read layer + record builder for the H4 static checks.

The H4 deterministic checks (architecture_graph_check / architecture_counter_check /
architecture_transaction_models) and the aggregating gate (architecture_static_gate) all need
the SAME thing: load the sealed contract set (modules / connections / obligations / requirements)
from the ACIR contract packages, and emit a machine-judgeable check_evidence record that carries a
POPULATION DENOMINATOR + a reverse_coverage verdict (plan §4.4, §9.2). Rather than each script
re-implementing the loader four times, that common layer lives here.

It reuses architecture_contract_ir's discovery/loader (single source of truth for how a contract
package is found + parsed) — a sibling import, resolved because .claude/scripts is sys.path[0] when
any of these scripts runs via `$BB_CAD_PYTHON .claude/scripts/<x>.py`.

Design invariants mirrored from the spine (H1/H2/H3):
  * py3.9 string type annotations (no bare PEP-604 unions at runtime);
  * fail-closed: a missing/again-unparseable source raises, never silently yields an empty set;
  * reverse_coverage is COMPUTED from (discovered vs checked vs exempted), never asserted.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import architecture_contract_ir as acir

SEVERITY_ORDER = ["none", "low", "medium", "high", "critical"]


def _sha_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def worst_severity(sevs: "list[str]") -> str:
    """The highest-ranked severity in the list; 'none' for an empty list."""
    worst = "none"
    for s in sevs:
        if SEVERITY_ORDER.index(s) > SEVERITY_ORDER.index(worst):
            worst = s
    return worst


def load_contract_set(root: "str | Path", design: str) -> dict:
    """Load every contract package into a structured bundle. Fail-closed (raises SystemExit via
    acir._load_doc) on a missing/unparseable source. Returns:
      {modules:[dict], connections:[dict], obligations:[dict], requirements:[dict],
       acir_id: str|None, sources: dict[kind, list[str(relpath)]]}
    modules is the flat list of module-contract docs; connections/obligations/requirements are the
    flattened item lists (not the wrapper docs)."""
    cdir = acir._contracts_dir(root, design)
    if not cdir.is_dir():
        raise SystemExit(f"ARCH_CHECK_CONTRACTS_DIR_MISSING: {cdir}")
    sources = acir._discover_sources(cdir)
    if not sources:
        raise SystemExit(f"ARCH_CHECK_NO_CONTRACTS: nothing under {cdir}")

    modules: "list[dict]" = []
    connections: "list[dict]" = []
    obligations: "list[dict]" = []
    requirements: "list[dict]" = []
    src_index: "dict[str, list[str]]" = {}
    for kind, paths in sources.items():
        for p in paths:
            doc = acir._load_doc(p)
            src_index.setdefault(kind, []).append(acir._rel(root, p))
            if kind == "modules":
                modules.append(doc)
            elif kind == "connections":
                connections.extend(doc.get("connections", []))
            elif kind == "obligations":
                obligations.extend(doc.get("obligations", []))
            elif kind == "requirements":
                requirements.extend(doc.get("requirements", []))

    index = acir.load_index(root, design)
    acir_id = index.get("acir_id") if index else None
    return {"modules": modules, "connections": connections, "obligations": obligations,
            "requirements": requirements, "acir_id": acir_id, "sources": src_index}


def make_check_record(check_id: str, gate: str, *, script: str, script_version: str,
                      population_definition: str, discovered: int, checked: int,
                      findings: "list[dict]", candidate_id: "str | None",
                      exemptions: "list[dict] | None" = None,
                      failure_owner: "str | None" = None,
                      remediation_class: "str | None" = None,
                      evidence_grade: "str | None" = "model-executed",
                      inputs_digest: str = "") -> dict:
    """Assemble one check_evidence record (architecture_static_report.schema §check_evidence).

    status / severity / reverse_coverage are DERIVED, never passed:
      * reverse_coverage = pass iff checked + exempted >= discovered (population proven exhaustive);
        else fail. A forward-only member check that never reverse-swept passes discovered=0 and is
        marked not_applicable ONLY if it genuinely has no population.
      * severity = worst finding severity (none iff no findings).
      * status = fail if any finding is high/critical OR reverse_coverage==fail;
                 partial if findings exist but only low/medium AND reverse_coverage==pass;
                 pass iff no findings and reverse_coverage in (pass, not_applicable).
    """
    exemptions = exemptions or []
    exempted = len(exemptions)
    sev = worst_severity([f.get("severity", "low") for f in findings])

    if discovered == 0 and checked == 0:
        reverse_coverage = "not_applicable"
    elif checked + exempted >= discovered:
        reverse_coverage = "pass"
    else:
        reverse_coverage = "fail"

    if sev in ("high", "critical") or reverse_coverage == "fail":
        status = "fail"
    elif findings:
        status = "partial"
    else:
        status = "pass"
    # a reverse-coverage failure is itself at least a HIGH severity (the denominator is unproven)
    if reverse_coverage == "fail" and SEVERITY_ORDER.index(sev) < SEVERITY_ORDER.index("high"):
        sev = "high"

    digest = _sha_bytes((check_id + "|" + str(inputs_digest) + "|" + json.dumps(
        findings, sort_keys=True, ensure_ascii=False)).encode())[:24]
    return {
        "check_id": check_id, "gate": gate, "script": script, "script_version": script_version,
        "status": status, "severity": sev,
        "population_definition": population_definition,
        "population_discovered": discovered, "population_checked": checked,
        "population_exempted": exempted, "reverse_coverage": reverse_coverage,
        "exemptions": exemptions, "findings": findings, "evidence_files": [],
        "candidate_id": candidate_id, "digest": "chk-" + digest,
        "failure_owner": failure_owner, "remediation_class": remediation_class,
        "evidence_grade": evidence_grade,
    }
