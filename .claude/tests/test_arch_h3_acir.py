#!/home/s8/Babel/.venv/bin/python
"""test_arch_h3_acir.py — ARCH-H3 ACIR layer (schemas + architecture_contract_ir.py) fixture.

Pins the plan §8 executable Architecture Contract IR: 5 new contract schemas + the assemble/
validate/render script. MAIN()-RUNNER (not pytest — the harness convention, see
test_arch_h2_topology.py): run as `$BB_CAD_PYTHON .claude/tests/test_arch_h3_acir.py`.

Asserts STRUCTURE + that the fail-closed guards actually FIRE (negative cases), never just
presence:
  A. schemas — the 5 schemas exist, are draft-07, additionalProperties:false, and a valid
     positive doc validates while a targeted negative (bad counter comparator / KPI w/o unit /
     one-way bidirectional-with-response / obligation missing owner) is REJECTED;
  B. build — assembles a well-formed contract set into an index (right section + ref counts),
     the acir_id is DETERMINISTIC across rebuilds and CHANGES on a contract byte change;
  C. references — a dangling connection endpoint, a bad module.requirements ref, and a bad
     obligation_ref each fail-closed with ACIR_DANGLING_REF (exit 1);
  D. sources — a schema-invalid source and an empty contracts dir fail-closed (exit 1);
  E. generate-views — renders module_tree/port_tables/system_graph + per-module interface
     skeleton + SVA template, every one marked derived=true w/ the current acir_id, and the
     views are deterministic; validate then reports clean;
  F. drift/staleness — mutating a source after build makes validate report drift; a view from
     an old acir_id is reported stale.
Every guard must fire exactly as expected; any drift is a non-zero exit.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PY = os.environ.get("BB_CAD_PYTHON", sys.executable)
SCRIPT = ROOT / ".claude" / "scripts" / "architecture_contract_ir.py"
SCHEMAS = ROOT / ".claude" / "schemas"

SCHEMA_NAMES = [
    "architecture_requirement.schema.json",
    "architecture_module_contract.schema.json",
    "architecture_connection_graph.schema.json",
    "architecture_obligation.schema.json",
    "architecture_contract_ir.schema.json",
]

results: "list[tuple[str, bool, str]]" = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, ok, detail))


def _schema(name: str) -> dict:
    return json.loads((SCHEMAS / name).read_text())


def _validates(rec: dict, schema_name: str) -> bool:
    import jsonschema
    try:
        jsonschema.Draft7Validator(_schema(schema_name)).validate(rec)
        return True
    except jsonschema.ValidationError:
        return False


def _run(root: Path, design: str, *args: str) -> "tuple[int, str]":
    p = subprocess.run([PY, str(SCRIPT), "--root", str(root), "--design", design, *args],
                       capture_output=True, text=True)
    return p.returncode, (p.stdout + p.stderr)


def _aside(tmp: Path) -> None:
    """Harness bans rm; move a temp tree aside under /tmp."""
    try:
        os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_h3done")))
    except OSError:
        pass


# --- canonical positive contract docs (reused across groups) --------------
def _good_docs() -> "dict[str, dict]":
    requirements = {
        "schema_version": "1.0", "design_name": "demo", "requirement_set_id": "req-x",
        "requirements": [
            {"requirement_id": "SYS-001", "statement": "Link recovers within bounded time.",
             "source": "idea:link", "kind": "functional", "verification_method": "formal",
             "evidence_class": "downstream_obligation", "status": "accepted",
             "obligation_refs": ["OBL-M11-FORMAL-01"]},
            {"requirement_id": "PERF-010", "statement": "Throughput >= 100 Gbps.",
             "source": "user-decision:UD-3", "kind": "performance",
             "verification_method": "measurement", "evidence_class": "declared", "status": "accepted",
             "kpi": {"metric": "throughput", "target": 100, "comparator": ">=", "unit": "Gbps",
                     "corner": "typ", "source_status": "budgeted"}},
        ],
    }
    m11 = {
        "schema_version": "1.0", "design_name": "demo", "module_id": "M11", "rtl_name": "d2d_endpoint",
        "clock_domains": ["clk_hipi"], "reset_domains": ["rst_hipi_n"],
        "ports": [
            {"name": "first_fault_evt_valid_o", "direction": "out", "width": 1,
             "semantic": "first_fault_event", "connection_id": "CONN-FF-M11"},
            {"name": "rx_data_i", "direction": "in", "width": "DATA_W", "semantic": "axi_r",
             "connection_id": "CONN-RX-M11"}],
        "instances": [{"instance": "u_replay_fifo", "cbb": "cbb_async_fifo_gray",
                       "parameters": {"DataWidth": 389, "Depth": 528}}],
        "counters": [{"counter_id": "CTR-M11-LINK-DOWN", "width": 6, "direction": "up",
                      "threshold": 32, "comparator": ">=", "safety_relevant": True,
                      "consuming_transition": "FSM-M11-LINK:LINK_DOWN"}],
        "requirements": ["SYS-001"], "obligations": ["OBL-M11-FORMAL-01"],
    }
    m05 = {
        "schema_version": "1.0", "design_name": "demo", "module_id": "M05", "rtl_name": "csr_ras",
        "clock_domains": ["clk_core"], "reset_domains": ["rst_core_n"],
        "ports": [
            {"name": "first_fault_evt_valid_i", "direction": "in", "width": 1,
             "semantic": "first_fault_event", "connection_id": "CONN-FF-M11"},
            {"name": "rx_data_o", "direction": "out", "width": "DATA_W", "semantic": "axi_r",
             "connection_id": "CONN-RX-M11"}],
    }
    connections = {
        "schema_version": "1.0", "design_name": "demo", "connection_graph_id": "conn-x",
        "connections": [
            {"connection_id": "CONN-FF-M11",
             "source": {"module_id": "M11", "port": "first_fault_evt_valid_o", "domain": "clk_hipi"},
             "sink": {"module_id": "M05", "port": "first_fault_evt_valid_i", "domain": "clk_core"},
             "direction": "unidirectional", "width": 1, "protocol": "custom-mailbox",
             "cdc_pattern": "handshake_2ff", "requirement": "SYS-001",
             "verification_obligation": "OBL-M11-FORMAL-01"},
            {"connection_id": "CONN-RX-M11",
             "source": {"module_id": "M05", "port": "rx_data_o"},
             "sink": {"module_id": "M11", "port": "rx_data_i"},
             "direction": "unidirectional", "width": "DATA_W"}],
    }
    obligations = {
        "schema_version": "1.0", "design_name": "demo", "obligation_set_id": "obl-x",
        "obligations": [{"obligation_id": "OBL-M11-FORMAL-01",
                         "claim": "Link recovers within bounded opportunities",
                         "owner_stage": "rtl-formal", "method": "JasperGold BMC + induction",
                         "inputs": ["generated/sva_templates/M11.sva"],
                         "acceptance": [{"proof_status": "proven"}],
                         "blocking_stage": "ready-for-verification",
                         "evidence_class": "downstream_obligation",
                         "source_requirement": "SYS-001", "status": "open"}],
    }
    return {"requirements": requirements, "m11": m11, "m05": m05,
            "connections": connections, "obligations": obligations}


def _seed(tmp: Path, docs: "dict[str, dict]") -> Path:
    """Write the contract docs (as .json projections) into a fresh design tree."""
    cdir = tmp / "designs" / "demo" / "architecture" / "contracts"
    (cdir / "modules").mkdir(parents=True, exist_ok=True)
    (cdir / "requirements.json").write_text(json.dumps(docs["requirements"]))
    (cdir / "connections.json").write_text(json.dumps(docs["connections"]))
    (cdir / "obligations.json").write_text(json.dumps(docs["obligations"]))
    (cdir / "modules" / "M11.json").write_text(json.dumps(docs["m11"]))
    (cdir / "modules" / "M05.json").write_text(json.dumps(docs["m05"]))
    return cdir


# ---------------------------------------------------------------------------
# A. schemas — draft-07 shape + positive validates + targeted negatives rejected
# ---------------------------------------------------------------------------
def test_schemas() -> None:
    import jsonschema
    for name in SCHEMA_NAMES:
        p = SCHEMAS / name
        check(f"schema.{name}.exists", p.is_file())
        if not p.is_file():
            continue
        sch = _schema(name)
        try:
            jsonschema.Draft7Validator.check_schema(sch)
            drafted = True
        except jsonschema.SchemaError:
            drafted = False
        check(f"schema.{name}.draft7", drafted)
        check(f"schema.{name}.closed", sch.get("additionalProperties") is False)

    docs = _good_docs()
    # positive
    check("schema.requirement.positive", _validates(docs["requirements"], "architecture_requirement.schema.json"))
    check("schema.module.positive", _validates(docs["m11"], "architecture_module_contract.schema.json"))
    check("schema.connection.positive", _validates(docs["connections"], "architecture_connection_graph.schema.json"))
    check("schema.obligation.positive", _validates(docs["obligations"], "architecture_obligation.schema.json"))

    # negatives — each mutates one field to an illegal value
    bad_counter = json.loads(json.dumps(docs["m11"]))
    bad_counter["counters"][0]["comparator"] = "LIKE"
    check("schema.module.bad_counter_comparator_rejected",
          not _validates(bad_counter, "architecture_module_contract.schema.json"))

    kpi_no_unit = json.loads(json.dumps(docs["requirements"]))
    del kpi_no_unit["requirements"][1]["kpi"]["unit"]
    check("schema.requirement.kpi_missing_unit_rejected",
          not _validates(kpi_no_unit, "architecture_requirement.schema.json"))

    unsourced = json.loads(json.dumps(docs["requirements"]))
    del unsourced["requirements"][0]["source"]
    check("schema.requirement.missing_source_rejected",
          not _validates(unsourced, "architecture_requirement.schema.json"))

    obl_no_owner = json.loads(json.dumps(docs["obligations"]))
    del obl_no_owner["obligations"][0]["owner_stage"]
    check("schema.obligation.missing_owner_stage_rejected",
          not _validates(obl_no_owner, "architecture_obligation.schema.json"))

    conn_extra = json.loads(json.dumps(docs["connections"]))
    conn_extra["connections"][0]["surprise"] = True
    check("schema.connection.additional_prop_rejected",
          not _validates(conn_extra, "architecture_connection_graph.schema.json"))


# ---------------------------------------------------------------------------
# B. build — index shape + deterministic acir_id + changes on byte change
# ---------------------------------------------------------------------------
def test_build() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_build_"))
    _seed(tmp, _good_docs())
    rc, out = _run(tmp, "demo", "build", "--authority-set-id", "auth-abc")
    ok = rc == 0 and '"valid": true' in out
    check("build.succeeds", ok, out[:200])
    try:
        d = json.loads(out)
        check("build.section_count", d.get("sections") == 5, str(d.get("sections")))
        check("build.reference_count", d.get("references", 0) >= 8, str(d.get("references")))
        acir1 = d.get("acir_id", "")
        check("build.acir_id_prefix", acir1.startswith("acir-"), acir1)
    except json.JSONDecodeError:
        acir1 = ""
        check("build.parseable", False, out[:120])

    # determinism: a second build of the same bytes yields the same acir_id
    rc2, out2 = _run(tmp, "demo", "build", "--authority-set-id", "auth-abc")
    acir2 = json.loads(out2).get("acir_id", "") if rc2 == 0 else ""
    check("build.acir_id_deterministic", bool(acir1) and acir1 == acir2, f"{acir1} vs {acir2}")

    # sensitivity: change a contract byte -> new acir_id
    cdir = tmp / "designs" / "demo" / "architecture" / "contracts"
    docs = _good_docs()
    docs["m11"]["counters"][0]["threshold"] = 64
    (cdir / "modules" / "M11.json").write_text(json.dumps(docs["m11"]))
    rc3, out3 = _run(tmp, "demo", "build", "--authority-set-id", "auth-abc")
    acir3 = json.loads(out3).get("acir_id", "") if rc3 == 0 else ""
    check("build.acir_id_changes_on_edit", bool(acir3) and acir3 != acir1, f"{acir1} -> {acir3}")

    # authority_set_id participates in the id
    rc4, out4 = _run(tmp, "demo", "build", "--authority-set-id", "auth-DIFFERENT")
    acir4 = json.loads(out4).get("acir_id", "") if rc4 == 0 else ""
    check("build.acir_id_binds_authority_set", bool(acir4) and acir4 != acir3, f"{acir3} -> {acir4}")
    _aside(tmp)


# ---------------------------------------------------------------------------
# C. references — dangling refs fail-closed
# ---------------------------------------------------------------------------
def test_references() -> None:
    # dangling connection endpoint
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_ref1_"))
    docs = _good_docs()
    docs["connections"]["connections"][0]["sink"] = {"module_id": "M99", "port": "ghost_i"}
    _seed(tmp, docs)
    rc, out = _run(tmp, "demo", "build")
    check("refs.dangling_endpoint_blocked", rc == 1 and "ACIR_DANGLING_REF" in out, out[:160])
    _aside(tmp)

    # module.requirements -> nonexistent requirement
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_ref2_"))
    docs = _good_docs()
    docs["m11"]["requirements"] = ["SYS-DOES-NOT-EXIST"]
    _seed(tmp, docs)
    rc, out = _run(tmp, "demo", "build")
    check("refs.bad_requirement_ref_blocked", rc == 1 and "ACIR_DANGLING_REF" in out, out[:160])
    _aside(tmp)

    # requirement.obligation_refs -> nonexistent obligation
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_ref3_"))
    docs = _good_docs()
    docs["requirements"]["requirements"][0]["obligation_refs"] = ["OBL-GHOST"]
    _seed(tmp, docs)
    rc, out = _run(tmp, "demo", "build")
    check("refs.bad_obligation_ref_blocked", rc == 1 and "ACIR_DANGLING_REF" in out, out[:160])
    _aside(tmp)

    # connection.response_path -> nonexistent connection
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_ref4_"))
    docs = _good_docs()
    docs["connections"]["connections"][0]["coupling"] = "request_response"
    docs["connections"]["connections"][0]["response_path"] = "CONN-NOPE"
    _seed(tmp, docs)
    rc, out = _run(tmp, "demo", "build")
    check("refs.bad_response_path_blocked", rc == 1 and "ACIR_DANGLING_REF" in out, out[:160])
    _aside(tmp)


# ---------------------------------------------------------------------------
# D. sources — schema-invalid source + empty dir fail-closed
# ---------------------------------------------------------------------------
def test_sources() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_src1_"))
    docs = _good_docs()
    docs["m11"]["counters"][0]["comparator"] = "LIKE"   # illegal enum
    _seed(tmp, docs)
    rc, out = _run(tmp, "demo", "build")
    check("sources.schema_invalid_blocked", rc == 1 and "ACIR_SOURCE_SCHEMA_INVALID" in out, out[:160])
    _aside(tmp)

    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_src2_"))
    (tmp / "designs" / "demo" / "architecture" / "contracts").mkdir(parents=True)
    rc, out = _run(tmp, "demo", "build")
    check("sources.empty_contracts_blocked", rc == 1 and "ACIR_NO_CONTRACTS" in out, out[:160])
    _aside(tmp)

    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_src3_"))
    rc, out = _run(tmp, "demo", "build")
    check("sources.missing_dir_blocked", rc == 1 and "ACIR_CONTRACTS_DIR_MISSING" in out, out[:160])
    _aside(tmp)


# ---------------------------------------------------------------------------
# E. generate-views — derived-marked, per-module, deterministic; validate clean
# ---------------------------------------------------------------------------
def test_generate_views() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_views_"))
    _seed(tmp, _good_docs())
    rc, _ = _run(tmp, "demo", "build", "--authority-set-id", "auth-abc")
    check("views.build_precondition", rc == 0)
    rc, out = _run(tmp, "demo", "generate-views")
    check("views.generate_succeeds", rc == 0 and '"valid": true' in out, out[:160])

    gdir = tmp / "designs" / "demo" / "architecture" / "generated"
    for v in ("module_tree.md", "port_tables.md", "system_graph.md"):
        check(f"views.{v}.written", (gdir / v).is_file())
    # per-module skeleton + SVA (2 modules)
    check("views.interface_skeleton.per_module",
          (gdir / "interface_skeleton" / "d2d_endpoint.sv").is_file()
          and (gdir / "interface_skeleton" / "csr_ras.sv").is_file())
    check("views.sva_templates.per_module",
          (gdir / "sva_templates" / "M11.sva").is_file()
          and (gdir / "sva_templates" / "M05.sva").is_file())

    # every view is DERIVED + banner present + carries the current acir_id
    idx = json.loads((gdir / "architecture_contract_ir.json").read_text())
    acir = idx["acir_id"]
    dv = idx.get("derived_views", [])
    check("views.count", len(dv) == 7, str(len(dv)))
    check("views.all_derived_true", all(v.get("derived") is True for v in dv))
    check("views.all_bound_to_acir", all(v.get("acir_id") == acir for v in dv))
    mt = (gdir / "module_tree.md").read_text()
    check("views.derived_banner_present", "DERIVED" in mt and acir in mt)
    sv = (gdir / "interface_skeleton" / "d2d_endpoint.sv").read_text()
    check("views.skeleton_has_ports", "first_fault_evt_valid_o" in sv and "module d2d_endpoint" in sv)

    # determinism: same digests on re-render
    digests1 = {v["view_path"]: v["content_digest"] for v in dv}
    _run(tmp, "demo", "generate-views")
    idx2 = json.loads((gdir / "architecture_contract_ir.json").read_text())
    digests2 = {v["view_path"]: v["content_digest"] for v in idx2.get("derived_views", [])}
    check("views.deterministic", digests1 == digests2)

    # validate reports clean
    rc, out = _run(tmp, "demo", "validate")
    check("views.validate_clean", rc == 0 and '"valid": true' in out, out[:160])
    _aside(tmp)


# ---------------------------------------------------------------------------
# F. drift / staleness — validate detects a post-build source mutation + stale view
# ---------------------------------------------------------------------------
def test_drift_staleness() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_drift_"))
    cdir = _seed(tmp, _good_docs())
    _run(tmp, "demo", "build", "--authority-set-id", "auth-abc")
    _run(tmp, "demo", "generate-views")

    # mutate a source AFTER build -> digest drift on validate
    docs = _good_docs()
    docs["m05"]["ports"][0]["semantic"] = "mutated_semantic"
    (cdir / "modules" / "M05.json").write_text(json.dumps(docs["m05"]))
    rc, out = _run(tmp, "demo", "validate")
    check("drift.source_mutation_detected", rc == 1 and '"valid": false' in out and "drift" in out.lower(),
          out[:200])
    _aside(tmp)

    # stale view (independent tree so it can't be masked by source drift): a derived view
    # carrying an old acir_id is reported stale
    tmp = Path(tempfile.mkdtemp(prefix="arch_h3_stale_"))
    _seed(tmp, _good_docs())
    _run(tmp, "demo", "build", "--authority-set-id", "auth-abc")
    _run(tmp, "demo", "generate-views")
    gdir = tmp / "designs" / "demo" / "architecture" / "generated"
    idx = json.loads((gdir / "architecture_contract_ir.json").read_text())
    stale_path = None
    if idx.get("derived_views"):
        stale_path = idx["derived_views"][0]["view_path"]
        idx["derived_views"][0]["acir_id"] = "acir-000000000000000000000000"
    (gdir / "architecture_contract_ir.json").write_text(json.dumps(idx))
    rc, out = _run(tmp, "demo", "validate")
    check("drift.stale_view_detected",
          rc == 1 and '"valid": false' in out and bool(stale_path) and stale_path in out, out[:200])
    _aside(tmp)


def main() -> int:
    print("ARCH-H3 ACIR layer fixtures")
    test_schemas()
    test_build()
    test_references()
    test_sources()
    test_generate_views()
    test_drift_staleness()

    passed = sum(1 for _, ok, _ in results if ok)
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        extra = f"  ({detail})" if (detail and not ok) else ""
        print(f"  [{tag}] {name}{extra}")
    total = len(results)
    print(f"\n{passed}/{total} ACIR guards fired as expected")
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
