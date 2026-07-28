#!/home/s8/Babel/.venv/bin/python
"""test_arch_h5_review_fanin.py — ARCH-H5 manifest-driven spec-review + fan-in fixture.

Pins the bba-architect refactor Phase H5 (plan §10, §5.8-5.9): the review is manifest-driven (the
integrator/release generates a review_input_manifest.json; the reviewer never globs), the review
report is a structured-findings artifact with a mandatory coverage declaration, and readiness is
computed by a deterministic fan-in validator — NOT a natural-language summary (§10.5). This is a
MAIN()-RUNNER test (not pytest — the harness convention, see test_arch_h4_gate.py): run it as
`$BB_CAD_PYTHON .claude/tests/test_arch_h5_review_fanin.py`.

It asserts STRUCTURE + that the guards actually FIRE (negative cases), not just presence:
  A. schemas — review_report + review_input_manifest are draft-07, additionalProperties:false,
     good validates, bad (missing coverage_declaration / bad severity / missing pointer) rejected;
  B. manifest generator — projects a sealed candidate deterministically (stable manifest_id),
     enumerates every sealed file with sha256/type/classification, expected_object_counts from ACIR;
  C. coverage-check — a full-coverage review passes; a truncated / candidate-mismatched review fails;
  D. fan-in — a clean 7-stage set is valid; each of {missing stage, a HIGH, tool_error, candidate
     mismatch, unowned obligation, no reverse-coverage, unreproduced HIGH, truncated review} flips
     valid=false with the matching reason.
Every guard must fire exactly as expected; any drift is a non-zero exit.
"""
from __future__ import annotations

import json
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCHEMAS = ROOT / ".claude" / "schemas"
SCRIPTS = ROOT / ".claude" / "scripts"
PYTHON = "/home/s8/Babel/.venv/bin/python"
CID = "ARCH-C-0001"

results: "list[tuple[str, bool, str]]" = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, bool(ok), detail))


def _run(args: "list[str]", cwd: "str | None" = None) -> "tuple[int, str]":
    env = dict(os.environ)
    env["CLAUDE_PROJECT_DIR"] = str(ROOT)
    env["BB_CAD_PYTHON"] = PYTHON
    p = subprocess.run(args, capture_output=True, text=True, env=env, cwd=cwd or str(ROOT))
    return p.returncode, (p.stdout + p.stderr)


# ---------------------------------------------------------------------------
# A. schemas
# ---------------------------------------------------------------------------
def test_schemas() -> None:
    import jsonschema
    for name, req in (("architecture_review_report", 12),
                      ("architecture_review_input_manifest", 8)):
        p = SCHEMAS / f"{name}.schema.json"
        check(f"schema.{name}.exists", p.is_file())
        if not p.is_file():
            continue
        s = json.loads(p.read_text())
        check(f"schema.{name}.draft07", s.get("$schema", "").endswith("draft-07/schema#"))
        check(f"schema.{name}.additionalProperties_false", s.get("additionalProperties") is False)
        check(f"schema.{name}.required_count", len(s.get("required", [])) >= req, str(len(s.get("required", []))))
        try:
            jsonschema.Draft7Validator.check_schema(s)
            check(f"schema.{name}.valid_metaschema", True)
        except Exception as e:  # noqa: BLE001
            check(f"schema.{name}.valid_metaschema", False, str(e)[:80])

    # review report: good validates, bad rejected
    rr = json.loads((SCHEMAS / "architecture_review_report.schema.json").read_text())
    good = {
        "artifact_type": "architecture_review_report", "design_name": "demo", "flow_id": "F1",
        "stage": "review", "worker": "bba-arch-review", "status": "pass",
        "evidence_grade": "independently-reviewed", "started_at": "t", "ended_at": "t",
        "architecture_candidate_id": CID, "findings": [],
        "coverage_declaration": {"manifest_object_count": 3, "objects_read": 3, "objects_reviewed": 3,
                                 "unread_objects": [], "unchecked_objects": [],
                                 "byte_coverage_complete": True, "reverse_discovery_performed": True},
    }
    v = jsonschema.Draft7Validator(rr)
    check("schema.review.good_validates", v.is_valid(good))

    no_cov = {k: val for k, val in good.items() if k != "coverage_declaration"}
    check("schema.review.missing_coverage_rejected", not v.is_valid(no_cov))

    bad_sev = json.loads(json.dumps(good))
    bad_sev["findings"] = [{"finding_id": "ARCH-RV-0001", "severity": "blocker", "category": "counter",
                            "candidate_id": CID, "object_ids": ["c"], "evidence": [{"path": "x", "pointer": "/p"}],
                            "invariant": "i", "owner_package": "WP", "blocking": True, "status": "open"}]
    check("schema.review.bad_severity_rejected", not v.is_valid(bad_sev))

    no_ptr = json.loads(json.dumps(good))
    no_ptr["findings"] = [{"finding_id": "ARCH-RV-0002", "severity": "high", "category": "counter",
                           "candidate_id": CID, "object_ids": ["c"], "evidence": [{"path": "x"}],
                           "invariant": "i", "owner_package": "WP", "blocking": True, "status": "open"}]
    check("schema.review.missing_pointer_rejected", not v.is_valid(no_ptr))

    # manifest: good validates, bad file type rejected
    mm = json.loads((SCHEMAS / "architecture_review_input_manifest.schema.json").read_text())
    gm = {
        "schema_version": "1.0", "artifact_type": "architecture_review_input_manifest",
        "design_name": "demo", "architecture_candidate_id": CID,
        "generated_by": "architecture_review_manifest.py", "generated_at": "t",
        "files": [{"path": "contract/modules/M01.json", "sha256": "a" * 64, "type": "json",
                   "required": True, "classification": "authored"}],
        "expected_object_counts": {"modules": 1},
    }
    vm = jsonschema.Draft7Validator(mm)
    check("schema.manifest.good_validates", vm.is_valid(gm))
    bad_type = json.loads(json.dumps(gm))
    bad_type["files"][0]["type"] = "verilog"
    check("schema.manifest.bad_type_rejected", not vm.is_valid(bad_type))


# ---------------------------------------------------------------------------
# helpers: build a sealed candidate in a tmp root (contracts -> ACIR -> seal)
# ---------------------------------------------------------------------------
def _seed_candidate(tmp: Path) -> "tuple[str, Path]":
    design = "demo"
    cdir = tmp / "designs" / design / "architecture" / "contracts"
    (cdir / "modules").mkdir(parents=True)
    m01 = {"schema_version": "1.0", "design_name": design, "module_id": "M01", "rtl_name": "m01",
           "clock_domains": ["clk"], "reset_domains": ["rst"],
           "ports": [{"name": "drv", "direction": "out", "width": 8, "semantic": "evt"},
                     {"name": "rsp_in", "direction": "in", "width": 8, "semantic": "rsp"}]}
    m02 = {"schema_version": "1.0", "design_name": design, "module_id": "M02", "rtl_name": "m02",
           "clock_domains": ["clk"], "reset_domains": ["rst"],
           "ports": [{"name": "sink_in", "direction": "in", "width": 8, "semantic": "evt"},
                     {"name": "rsp_out", "direction": "out", "width": 8, "semantic": "rsp"}]}
    (cdir / "modules" / "M01.json").write_text(json.dumps(m01))
    (cdir / "modules" / "M02.json").write_text(json.dumps(m02))
    (cdir / "connections.json").write_text(json.dumps({
        "schema_version": "1.0", "design_name": design, "connection_graph_id": "cg",
        "connections": [
            {"connection_id": "CONN-1", "source": {"module_id": "M01", "port": "drv"},
             "sink": {"module_id": "M02", "port": "sink_in"}, "direction": "unidirectional",
             "width": 8, "coupling": "request_response", "response_path": "CONN-2", "error_behavior": "DECERR"},
            {"connection_id": "CONN-2", "source": {"module_id": "M02", "port": "rsp_out"},
             "sink": {"module_id": "M01", "port": "rsp_in"}, "direction": "unidirectional",
             "width": 8, "coupling": "none", "error_behavior": "DECERR"}]}))
    _run([PYTHON, str(SCRIPTS / "architecture_contract_ir.py"), "--root", str(tmp),
          "--design", design, "build"])
    c = str(cdir)
    rc, out = _run([PYTHON, str(SCRIPTS / "architecture_candidate.py"), "--root", str(tmp),
                    "--design", design, "seal", "--src-root", str(tmp),
                    "--contract", f"{c}/modules/M01.json", "--contract", f"{c}/modules/M02.json",
                    "--contract", f"{c}/connections.json"])
    cid = json.loads(out).get("architecture_candidate_id") if rc == 0 else None
    return cid, tmp / "designs" / design / "architecture"


# ---------------------------------------------------------------------------
# B. manifest generator
# ---------------------------------------------------------------------------
def test_manifest_generator() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h5_gen_"))
    cid, archdir = _seed_candidate(tmp)
    check("manifest.seal_ok", cid is not None, str(cid))
    if not cid:
        _stash(tmp)
        return
    gen = str(SCRIPTS / "architecture_review_manifest.py")
    rc, out = _run([PYTHON, gen, "--root", str(tmp), "--design", "demo", "build", "--candidate-id", cid])
    check("manifest.build_rc0", rc == 0, out[:120])
    man_path = archdir / "reports" / "architecture_review_input_manifest.json"
    check("manifest.emitted", man_path.is_file())
    if man_path.is_file():
        man = json.loads(man_path.read_text())
        check("manifest.candidate_bound", man.get("architecture_candidate_id") == cid)
        check("manifest.all_files_have_sha",
              all(len(f.get("sha256", "")) == 64 for f in man.get("files", [])))
        check("manifest.files_classified",
              all(f.get("classification") in ("authored", "generated", "legacy", "tombstone")
                  for f in man.get("files", [])))
        check("manifest.expected_counts_modules", man.get("expected_object_counts", {}).get("modules") == 2,
              str(man.get("expected_object_counts")))
        first_id = man.get("manifest_id")
        # deterministic: a rebuild yields the same manifest_id
        _run([PYTHON, gen, "--root", str(tmp), "--design", "demo", "build", "--candidate-id", cid])
        man2 = json.loads(man_path.read_text())
        check("manifest.deterministic_id", man2.get("manifest_id") == first_id)
    _stash(tmp)


# ---------------------------------------------------------------------------
# C. coverage-check
# ---------------------------------------------------------------------------
def test_coverage_check() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h5_cov_"))
    cid, archdir = _seed_candidate(tmp)
    if not cid:
        check("coverage.seal_ok", False)
        _stash(tmp)
        return
    gen = str(SCRIPTS / "architecture_review_manifest.py")
    _run([PYTHON, gen, "--root", str(tmp), "--design", "demo", "build", "--candidate-id", cid])
    man = json.loads((archdir / "reports" / "architecture_review_input_manifest.json").read_text())
    allobj = sorted({o for f in man["files"] for o in f.get("object_ids", [])})

    def cov(byte_ok=True, rev=True, cand=cid, reviewed=None):
        return {"architecture_candidate_id": cand, "coverage_declaration": {
            "manifest_object_count": len(allobj), "objects_read": len(man["files"]),
            "objects_reviewed": len(allobj) if reviewed is None else reviewed,
            "unread_objects": [], "unchecked_objects": [],
            "byte_coverage_complete": byte_ok, "reverse_discovery_performed": rev}}

    def cc(report: dict) -> bool:
        rp = tmp / "rev.json"
        rp.write_text(json.dumps(report))
        rc, _ = _run([PYTHON, gen, "--root", str(tmp), "--design", "demo", "coverage-check",
                      "--candidate-id", cid, "--review-report", str(rp)])
        return rc == 0

    check("coverage.full_passes", cc(cov()))
    check("coverage.truncated_fails", not cc(cov(byte_ok=False)))
    check("coverage.no_reverse_fails", not cc(cov(rev=False)))
    check("coverage.candidate_mismatch_fails", not cc(cov(cand="ARCH-C-9999")))
    _stash(tmp)


# ---------------------------------------------------------------------------
# D. fan-in validator
# ---------------------------------------------------------------------------
def _reports(rd: Path, mutate=None) -> None:
    def rpt(stage, **extra):
        r = {"artifact_type": f"architecture_{stage}_report", "design_name": "demo", "flow_id": "F1",
             "stage": stage, "worker": f"bba-arch-{stage}", "status": "pass",
             "evidence_grade": "mutation-demonstrated", "started_at": "t", "ended_at": "t",
             "input_ids": {"acir_id": "acir-1", "authority_set_id": "as-1",
                           "architecture_candidate_id": CID}}
        r.update(extra)
        (rd / f"architecture_{stage}_report.json").write_text(json.dumps(r))
    for s in ("contract", "prd", "module"):
        rpt(s)
    rpt("system", obligations=[{"obligation_id": "OB-1", "owner_stage": "pd", "blocking_stage": "synth"}])
    rpt("integration", architecture_candidate_id=CID)
    rpt("static", architecture_candidate_id=CID,
        gate_summary={"critical": 0, "high": 0, "reverse_coverage_all_pass": True, "gate_pass": True})
    rpt("review", architecture_candidate_id=CID, findings=[],
        coverage_declaration={"byte_coverage_complete": True, "reverse_discovery_performed": True,
                              "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                              "unread_objects": [], "unchecked_objects": []})
    # AC-G8 endpoint report (mandatory fan-in check, HV-ARCH-EP-01) — clean synthetic
    (rd / "architecture_endpoint_report.json").write_text(json.dumps({
        "artifact_type": "architecture_endpoint_report", "design_name": "demo", "flow_id": "F1",
        "stage": "static", "worker": "bba-arch-static", "status": "pass",
        "evidence_grade": "model-executed", "started_at": "t", "ended_at": "t",
        "architecture_candidate_id": CID,
        "endpoint_summary": {"critical": 0, "high": 0, "gate_pass": True,
                             "reverse_coverage_all_pass": True}, "findings": []}))
    if mutate:
        mutate(rd, rpt)


def _fanin(rd: Path) -> "tuple[bool, list[str]]":
    rc, out = _run([PYTHON, str(SCRIPTS / "validate_architecture_fanin.py"), "--reports-dir", str(rd)])
    try:
        r = json.loads(out)
    except json.JSONDecodeError:
        return False, [out[:80]]
    return r["valid"], [c["name"] for c in r["checks"] if not c["pass"]]


def test_fanin() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h5_fanin_"))

    def scenario(name: str, mutate, expect_valid: bool, expect_fail: "str | None" = None) -> None:
        rd = tmp / name / "reports"
        rd.mkdir(parents=True)
        _reports(rd, mutate)
        valid, failed = _fanin(rd)
        check(f"fanin.{name}.valid", valid == expect_valid, f"valid={valid} failed={failed}")
        if expect_fail:
            check(f"fanin.{name}.fires_{expect_fail}", expect_fail in failed, str(failed))

    scenario("clean", None, True)
    scenario("missing_static",
             lambda rd, rpt: (rd / "architecture_static_report.json").unlink(), False, "all_stages_present")
    scenario("a_high",
             lambda rd, rpt: rpt("review", architecture_candidate_id=CID,
                                 coverage_declaration={"byte_coverage_complete": True, "reverse_discovery_performed": True,
                                                       "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                                                       "unread_objects": [], "unchecked_objects": []},
                                 findings=[{"finding_id": "ARCH-RV-0001", "severity": "high", "category": "connectivity",
                                            "candidate_id": CID, "object_ids": ["M1"], "evidence": [{"path": "x", "pointer": "/p"}],
                                            "invariant": "i", "reproduction": "graph query", "owner_package": "WP-1",
                                            "blocking": True, "status": "open"}]),
             False, "zero_critical_zero_high")
    scenario("tool_error_static",
             lambda rd, rpt: rpt("static", status="tool_error", architecture_candidate_id=CID,
                                 gate_summary={"critical": 0, "high": 0, "reverse_coverage_all_pass": True}),
             False, "all_stages_passed_no_tool_error")
    scenario("candidate_mismatch",
             lambda rd, rpt: rpt("review", architecture_candidate_id="ARCH-C-9999", findings=[],
                                 coverage_declaration={"byte_coverage_complete": True, "reverse_discovery_performed": True,
                                                       "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                                                       "unread_objects": [], "unchecked_objects": []}),
             False, "candidate_id_agreement")
    scenario("unowned_obligation",
             lambda rd, rpt: rpt("system", obligations=[{"obligation_id": "OB-X"}]),
             False, "every_obligation_owned")
    scenario("no_reverse_cov",
             lambda rd, rpt: rpt("static", architecture_candidate_id=CID,
                                 gate_summary={"critical": 0, "high": 0, "reverse_coverage_all_pass": False}),
             False, "reverse_coverage_present")
    scenario("unreproduced_high",
             lambda rd, rpt: rpt("review", architecture_candidate_id=CID,
                                 coverage_declaration={"byte_coverage_complete": True, "reverse_discovery_performed": True,
                                                       "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                                                       "unread_objects": [], "unchecked_objects": []},
                                 findings=[{"finding_id": "ARCH-RV-0002", "severity": "high", "category": "counter",
                                            "candidate_id": CID, "object_ids": ["C1"], "evidence": [{"path": "x", "pointer": "/p"}],
                                            "invariant": "i", "reproduction": "", "owner_package": "WP-1",
                                            "blocking": False, "status": "open"}]),
             False, "no_unreproduced_high_plus")
    scenario("truncated_review",
             lambda rd, rpt: rpt("review", architecture_candidate_id=CID, findings=[],
                                 coverage_declaration={"byte_coverage_complete": False, "reverse_discovery_performed": True,
                                                       "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                                                       "unread_objects": [], "unchecked_objects": []}),
             False, "review_coverage_declared")
    _stash(tmp)


def _stash(tmp: Path) -> None:
    try:
        os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))
    except OSError:
        pass


def main() -> int:
    print("ARCH-H5 review-manifest + fan-in fixtures")
    test_schemas()
    test_manifest_generator()
    test_coverage_check()
    test_fanin()

    passed = sum(1 for _, ok, _ in results if ok)
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        extra = f"  ({detail})" if (detail and not ok) else ""
        print(f"  [{tag}] {name}{extra}")
    total = len(results)
    print(f"\n{passed}/{total} H5 review+fanin guards fired as expected")
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
