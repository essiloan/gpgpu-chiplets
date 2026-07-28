#!/home/s8/Babel/.venv/bin/python
"""test_arch_h4_gate.py — ARCH-H4 architecture static gate + mutation suite fixture.

Pins plan §9 (the AC-Gn architecture gate) + §3.1/§4.4 (reverse-discovery denominator) + §9.3
(mutation suite has teeth). MAIN()-RUNNER (not pytest — the harness convention, see
test_arch_h3_acir.py): run as `$BB_CAD_PYTHON .claude/tests/test_arch_h4_gate.py`.

Asserts STRUCTURE + that the checks/gate/mutation FIRE (negative cases), never just presence:
  A. schema — architecture_static_report.schema.json exists, draft-07, additionalProperties:false;
     a valid report validates; a bad status enum + a bad reverse_coverage enum are REJECTED.
  B. graph check — a clean design passes with reverse_coverage=pass; an undriven input, an
     unsourced output, and a dangling connection endpoint each produce a high/critical finding;
     an `optional` port is exempted from the denominator (not a finding).
  C. counter check — a healthy safety counter passes; the count[N:0]==THRESHOLD dead-guard
     (width 5, ==32) is CRITICAL; a symbolic threshold is a declared non-pass; a non-safety
     counter is exempted (reverse-discovery population = safety counters only).
  D. transaction check — a request_response with a resolvable response_path passes; a missing
     response_path and a missing error_behavior each fire; a response-of-a-response loop fires.
  E. gate aggregation — clean+mutation => gate_pass True, status pass, evidence_grade lifts to
     mutation-demonstrated; a dead-counter design => gate_pass False, status fail, 0 high<=2
     leniency (a single CRITICAL fails closed); reverse_coverage rolled up.
  F. mutation suite — every RUNNABLE family is caught; the gate-blind-spot ghost object is caught
     (proving reverse discovery); mutations_caught == mutations_total; denominator reported.
  G. bb-gate wiring — domain=architecture is registered in gate_runner + render_gate_config
     (or explicitly reports the wiring is pending, never a false green).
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
SCRIPTS = ROOT / ".claude" / "scripts"
SCHEMAS = ROOT / ".claude" / "schemas"
GRAPH = SCRIPTS / "architecture_graph_check.py"
COUNTER = SCRIPTS / "architecture_counter_check.py"
TXN = SCRIPTS / "architecture_transaction_models.py"
GATE = SCRIPTS / "architecture_static_gate.py"
MUTATION = SCRIPTS / "architecture_mutation_runner.py"
STATIC_SCHEMA = SCHEMAS / "architecture_static_report.schema.json"

results: "list[tuple[str, bool, str]]" = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, bool(ok), detail))


def _aside(tmp: Path) -> None:
    """Harness bans rm; move a temp tree aside under /tmp."""
    try:
        os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))
    except OSError:
        pass


def _run(script: Path, *args: str) -> "tuple[int, dict]":
    p = subprocess.run([PY, str(script), *args], capture_output=True, text=True)
    try:
        return p.returncode, json.loads(p.stdout)
    except json.JSONDecodeError:
        return p.returncode, {"_stdout": p.stdout[:400], "_stderr": p.stderr[:400]}


def _seed(tmp: Path, design: str, modules: "list[dict]", connections: "list[dict]") -> None:
    """Write a contract set (module docs + connection graph + a minimal ACIR index) into tmp."""
    cdir = tmp / "designs" / design / "architecture" / "contracts"
    (cdir / "modules").mkdir(parents=True, exist_ok=True)
    gen = tmp / "designs" / design / "architecture" / "generated"
    gen.mkdir(parents=True, exist_ok=True)
    (gen / "architecture_contract_ir.json").write_text(json.dumps({"acir_id": f"acir-{design}"}))
    for m in modules:
        (cdir / "modules" / f"{m['module_id']}.json").write_text(json.dumps(m))
    (cdir / "connections.json").write_text(json.dumps(
        {"schema_version": "1.0", "design_name": design, "connection_graph_id": "cg",
         "connections": connections}))


def _mod(mid: str, ports: "list[dict]", counters: "list[dict] | None" = None) -> dict:
    return {"schema_version": "1.0", "design_name": "d", "module_id": mid, "rtl_name": mid.lower(),
            "clock_domains": ["clk"], "reset_domains": ["rst"], "ports": ports,
            "counters": counters or []}


def _port(name: str, direction: str, semantic: str = "s", **kw: object) -> dict:
    p = {"name": name, "direction": direction, "width": 8, "semantic": semantic}
    p.update(kw)
    return p


def _conn(cid: str, s_mod: str, s_port: str, k_mod: str, k_port: str, **kw: object) -> dict:
    c = {"connection_id": cid, "source": {"module_id": s_mod, "port": s_port},
         "sink": {"module_id": k_mod, "port": k_port}, "direction": "unidirectional", "width": 8}
    c.update(kw)
    return c


def _findings_by_sev(rec: dict) -> "dict[str, int]":
    out: "dict[str, int]" = {}
    for f in rec.get("findings", []):
        out[f["severity"]] = out.get(f["severity"], 0) + 1
    return out


# ---------------------------------------------------------------------------
# A. schema
# ---------------------------------------------------------------------------
def test_schema() -> None:
    import jsonschema
    check("schema.exists", STATIC_SCHEMA.is_file())
    if not STATIC_SCHEMA.is_file():
        return
    sch = json.loads(STATIC_SCHEMA.read_text())
    check("schema.draft07", sch.get("$schema", "").endswith("draft-07/schema#"))
    check("schema.additionalProperties_false", sch.get("additionalProperties") is False)
    try:
        jsonschema.Draft7Validator.check_schema(sch)
        check("schema.valid_metaschema", True)
    except Exception as e:  # noqa: BLE001
        check("schema.valid_metaschema", False, str(e)[:80])

    good = {
        "artifact_type": "architecture_static_report", "design_name": "demo",
        "flow_id": "ARCH-demo-1", "stage": "static", "worker": "bba-arch-static",
        "status": "pass", "evidence_grade": "model-executed",
        "started_at": "2026-07-14T00:00:00Z", "ended_at": "2026-07-14T00:01:00Z",
        "check_evidence": [{"check_id": "AC-G5-connectivity", "gate": "AC-G5", "status": "pass",
                            "severity": "none", "population_definition": "ports",
                            "population_discovered": 4, "population_checked": 4,
                            "reverse_coverage": "pass"}],
    }
    v = jsonschema.Draft7Validator(sch)
    check("schema.good_validates", not list(v.iter_errors(good)))
    bad_status = json.loads(json.dumps(good)); bad_status["status"] = "green"
    check("schema.bad_status_rejected", bool(list(v.iter_errors(bad_status))))
    bad_rev = json.loads(json.dumps(good))
    bad_rev["check_evidence"][0]["reverse_coverage"] = "maybe"
    check("schema.bad_reverse_coverage_rejected", bool(list(v.iter_errors(bad_rev))))


# ---------------------------------------------------------------------------
# B. graph check
# ---------------------------------------------------------------------------
def test_graph_check() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h4_graph_"))
    # clean: M01.drv -> M02.sink; M02.rsp_out -> M01.rsp_in
    clean_mods = [_mod("M01", [_port("drv", "out"), _port("rsp_in", "in")]),
                  _mod("M02", [_port("sink", "in"), _port("rsp_out", "out")])]
    clean_conns = [_conn("CONN-1", "M01", "drv", "M02", "sink"),
                   _conn("CONN-2", "M02", "rsp_out", "M01", "rsp_in")]
    _seed(tmp, "clean", clean_mods, clean_conns)
    rc, rec = _run(GRAPH, "--root", str(tmp), "--design", "clean")
    check("graph.clean_pass", rc == 0 and rec.get("status") == "pass", str(rec.get("status")))
    check("graph.clean_reverse_pass", rec.get("reverse_coverage") == "pass")
    check("graph.clean_denominator", rec.get("population_discovered") == 4,
          str(rec.get("population_discovered")))

    # defective: M01.lonely_out (no sink), M02.orphan_in (no driver), M02.opt_in optional (exempt)
    bad_mods = [_mod("M01", [_port("drv", "out"), _port("lonely_out", "out")]),
                _mod("M02", [_port("sink", "in"), _port("orphan_in", "in"),
                             _port("opt_in", "in", optional=True)])]
    bad_conns = [_conn("CONN-1", "M01", "drv", "M02", "sink")]
    _seed(tmp, "bad", bad_mods, bad_conns)
    rc, rec = _run(GRAPH, "--root", str(tmp), "--design", "bad")
    sev = _findings_by_sev(rec)
    check("graph.bad_fails", rc == 1 and rec.get("status") == "fail", str(rec.get("status")))
    check("graph.bad_two_highs", sev.get("high", 0) == 2, str(sev))
    ids = {f["object_id"] for f in rec.get("findings", [])}
    check("graph.unsourced_output_flagged", "M01::lonely_out" in ids, str(ids))
    check("graph.undriven_input_flagged", "M02::orphan_in" in ids, str(ids))
    check("graph.optional_exempted",
          any(e["object_id"] == "M02::opt_in" for e in rec.get("exemptions", [])),
          str(rec.get("exemptions")))

    # dangling connection endpoint -> critical
    dangle_conns = [_conn("CONN-1", "M01", "drv", "M02", "sink"),
                    _conn("CONN-9", "M01", "drv", "M02", "ghost_port")]
    _seed(tmp, "dangle", clean_mods, dangle_conns)
    rc, rec = _run(GRAPH, "--root", str(tmp), "--design", "dangle")
    check("graph.dangling_endpoint_critical",
          any(f["severity"] == "critical" for f in rec.get("findings", [])), str(rec.get("findings")))
    _aside(tmp)


# ---------------------------------------------------------------------------
# C. counter check
# ---------------------------------------------------------------------------
def test_counter_check() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h4_counter_"))

    def ctr(cid, width, threshold, comparator, safety=True, **kw):
        c = {"counter_id": cid, "width": width, "direction": "up", "threshold": threshold,
             "comparator": comparator, "safety_relevant": safety, "terminal_behavior": "abort"}
        c.update(kw)
        return c

    # healthy: width 6 (max 63) >= 32, >= comparator
    _seed(tmp, "ok", [_mod("M01", [_port("p", "out")], counters=[ctr("CTR-ok", 6, 32, ">=")])], [])
    rc, rec = _run(COUNTER, "--root", str(tmp), "--design", "ok")
    check("counter.healthy_pass", rc == 0 and rec.get("status") == "pass", str(rec.get("status")))
    check("counter.healthy_reverse_pass", rec.get("reverse_coverage") == "pass")

    # dead guard: width 5 (max 31), ==32 -> unreachable -> CRITICAL (the M13/M16 project bug)
    _seed(tmp, "dead", [_mod("M01", [_port("p", "out")], counters=[ctr("CTR-dead", 5, 32, "==")])], [])
    rc, rec = _run(COUNTER, "--root", str(tmp), "--design", "dead")
    check("counter.dead_guard_critical",
          rc == 1 and rec.get("severity") == "critical", f"{rec.get('status')}/{rec.get('severity')}")
    check("counter.dead_guard_reason",
          any("dead guard" in (f.get("detail") or "") or "can never equal" in (f.get("detail") or "")
              for f in rec.get("findings", [])), str(rec.get("findings")))

    # symbolic threshold -> declared non-pass (medium), not a silent pass
    _seed(tmp, "sym", [_mod("M01", [_port("p", "out")], counters=[ctr("CTR-sym", 6, "PARAM_N", ">=")])], [])
    rc, rec = _run(COUNTER, "--root", str(tmp), "--design", "sym")
    check("counter.symbolic_not_pass", rec.get("status") != "pass", str(rec.get("status")))

    # non-safety counter exempted from the reverse-discovery population
    _seed(tmp, "nonsafety",
          [_mod("M01", [_port("p", "out")], counters=[ctr("CTR-x", 5, 32, "==", safety=False)])], [])
    rc, rec = _run(COUNTER, "--root", str(tmp), "--design", "nonsafety")
    check("counter.nonsafety_exempted",
          rec.get("status") == "pass" and rec.get("population_discovered") == 0,
          f"{rec.get('status')}/disc={rec.get('population_discovered')}")
    _aside(tmp)


# ---------------------------------------------------------------------------
# D. transaction check
# ---------------------------------------------------------------------------
def test_transaction_check() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h4_txn_"))
    mods = [_mod("M01", [_port("req", "out"), _port("rsp_in", "in")]),
            _mod("M02", [_port("req_in", "in"), _port("rsp", "out")])]
    # clean: request_response CONN-1 with a resolvable response_path CONN-2
    clean = [_conn("CONN-1", "M01", "req", "M02", "req_in", coupling="request_response",
                   response_path="CONN-2", error_behavior="DECERR"),
             _conn("CONN-2", "M02", "rsp", "M01", "rsp_in", coupling="none", error_behavior="DECERR")]
    _seed(tmp, "clean", mods, clean)
    rc, rec = _run(TXN, "--root", str(tmp), "--design", "clean")
    check("txn.clean_pass", rc == 0 and rec.get("status") == "pass", str(rec.get("status")))

    # missing response_path
    noresp = [_conn("CONN-1", "M01", "req", "M02", "req_in", coupling="request_response",
                    error_behavior="DECERR")]
    _seed(tmp, "noresp", mods, noresp)
    rc, rec = _run(TXN, "--root", str(tmp), "--design", "noresp")
    check("txn.missing_response_fires",
          rc == 1 and any("response_path" in (f.get("detail") or "") for f in rec.get("findings", [])),
          str(rec.get("findings")))

    # missing error_behavior -> medium finding
    noerr = [_conn("CONN-1", "M01", "req", "M02", "req_in", coupling="request_response",
                   response_path="CONN-2"),
             _conn("CONN-2", "M02", "rsp", "M01", "rsp_in", coupling="none", error_behavior="DECERR")]
    _seed(tmp, "noerr", mods, noerr)
    rc, rec = _run(TXN, "--root", str(tmp), "--design", "noerr")
    check("txn.missing_error_behavior_fires",
          any("error_behavior" in (f.get("detail") or "") for f in rec.get("findings", [])),
          str(rec.get("findings")))

    # response-of-a-response loop (double completion)
    loop = [_conn("CONN-1", "M01", "req", "M02", "req_in", coupling="request_response",
                  response_path="CONN-2", error_behavior="DECERR"),
            _conn("CONN-2", "M02", "rsp", "M01", "rsp_in", coupling="request_response",
                  response_path="CONN-1", error_behavior="DECERR")]
    _seed(tmp, "loop", mods, loop)
    rc, rec = _run(TXN, "--root", str(tmp), "--design", "loop")
    check("txn.double_completion_fires",
          any("double-completion" in (f.get("invariant") or "") for f in rec.get("findings", [])),
          str(rec.get("findings")))
    _aside(tmp)


# ---------------------------------------------------------------------------
# E. gate aggregation
# ---------------------------------------------------------------------------
def test_gate() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h4_gate_"))
    # a mutation report to fold in (run the suite once into a file)
    mut_out = tmp / "mut.json"
    rc, _ = _run(MUTATION, "--scratch-root", str(tmp / "scratch"), "--out", str(mut_out))
    check("gate.mutation_report_ok", rc == 0 and mut_out.is_file())

    mods = [_mod("M01", [_port("drv", "out"), _port("rsp_in", "in")],
                 counters=[{"counter_id": "CTR-a", "width": 6, "direction": "up", "threshold": 32,
                            "comparator": ">=", "safety_relevant": True, "terminal_behavior": "abort"}]),
            _mod("M02", [_port("sink", "in"), _port("rsp_out", "out")])]
    conns = [_conn("CONN-1", "M01", "drv", "M02", "sink", coupling="request_response",
                   response_path="CONN-2", error_behavior="DECERR"),
             _conn("CONN-2", "M02", "rsp_out", "M01", "rsp_in", coupling="none", error_behavior="DECERR")]
    _seed(tmp, "clean", mods, conns)
    rc, summ = _run(GATE, "--root", str(tmp), "--design", "clean", "--candidate-id", "ARCH-C0001",
                    "--mutation-report", str(mut_out))
    check("gate.clean_pass", rc == 0 and summ.get("gate_pass") is True, str(summ))
    rpt = json.loads((tmp / "designs" / "clean" / "architecture" / "reports"
                      / "architecture_static_report.json").read_text())
    check("gate.clean_status_pass", rpt.get("status") == "pass", str(rpt.get("status")))
    check("gate.clean_grade_mutation_demonstrated",
          rpt.get("evidence_grade") == "mutation-demonstrated", str(rpt.get("evidence_grade")))
    check("gate.clean_report_validates", _report_validates(rpt))

    # dead-counter design: a single CRITICAL must fail closed (high<=2 leniency retired)
    bad_mods = [_mod("M01", [_port("drv", "out"), _port("rsp_in", "in")],
                     counters=[{"counter_id": "CTR-d", "width": 5, "direction": "up",
                                "threshold": 32, "comparator": "==", "safety_relevant": True,
                                "terminal_behavior": "fatal"}]),
                _mod("M02", [_port("sink", "in"), _port("rsp_out", "out")])]
    _seed(tmp, "bad", bad_mods, conns)
    rc, summ = _run(GATE, "--root", str(tmp), "--design", "bad", "--candidate-id", "ARCH-C0001",
                    "--mutation-report", str(mut_out))
    check("gate.dead_counter_fails", rc == 1 and summ.get("gate_pass") is False, str(summ))
    check("gate.dead_counter_has_critical", summ.get("critical", 0) >= 1, str(summ))
    _aside(tmp)


# ---------------------------------------------------------------------------
# F. mutation suite
# ---------------------------------------------------------------------------
def test_mutation_suite() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h4_mut_"))
    rc, res = _run(MUTATION, "--scratch-root", str(tmp), "--pretty")
    summ = res.get("mutation_summary", res)
    check("mutation.all_required_caught", rc == 0 and summ.get("all_required_families_caught") is True,
          str(summ))
    check("mutation.no_uncaught",
          summ.get("mutations_caught") == summ.get("mutations_total"),
          f"{summ.get('mutations_caught')}/{summ.get('mutations_total')}")
    check("mutation.has_blind_spot_probe", summ.get("blind_spot_mutations", 0) >= 1, str(summ))
    # the ghost-object (Enumeration blind spot) must be among the caught
    ev = res.get("mutation_evidence", [])
    ghost = [e for e in ev if e.get("expected") == "gate_blind_spot"]
    check("mutation.ghost_object_caught", bool(ghost) and all(e["caught"] for e in ghost),
          str(ghost))
    check("mutation.reports_denominator",
          "families_required" in summ and "families_pending" in summ, str(summ.keys()))
    _aside(tmp)


# ---------------------------------------------------------------------------
# G. bb-gate wiring
# ---------------------------------------------------------------------------
def test_bb_gate_wiring() -> None:
    runner = (ROOT / ".claude" / "skills" / "_gate_common" / "gate_runner.py").read_text()
    render = (ROOT / ".claude" / "skills" / "_gate_common" / "render_gate_config.py").read_text()
    check("bb_gate.runner_has_architecture", '"architecture"' in runner or "'architecture'" in runner,
          "GATE_CONFIGS['architecture'] present")
    check("bb_gate.render_has_architecture",
          '"architecture"' in render or "'architecture'" in render,
          "SCHEMA_BY_GATE/PASS_CRITERIA['architecture'] present")


def _report_validates(rpt: dict) -> bool:
    import jsonschema
    sch = json.loads(STATIC_SCHEMA.read_text())
    return not list(jsonschema.Draft7Validator(sch).iter_errors(rpt))


def main() -> int:
    print("ARCH-H4 static gate + mutation fixtures")
    test_schema()
    test_graph_check()
    test_counter_check()
    test_transaction_check()
    test_gate()
    test_mutation_suite()
    test_bb_gate_wiring()

    passed = sum(1 for _, ok, _ in results if ok)
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        extra = f"  ({detail})" if (detail and not ok) else ""
        print(f"  [{tag}] {name}{extra}")
    total = len(results)
    print(f"\n{passed}/{total} H4 gate guards fired as expected")
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
