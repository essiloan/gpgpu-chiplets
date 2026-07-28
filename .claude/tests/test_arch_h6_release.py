#!/home/s8/Babel/.venv/bin/python
"""test_arch_h6_release.py — ARCH-H6 release + promotion + gate + hooks + handoff-binding fixture.

Pins the bba-architect refactor Phase H6 (plan §5.9, §9, §18.2): the release is DETERMINISTIC —
assemble_architecture_release.py rolls the 7 stage reports into architecture_release_report.json
(MIN evidence-grade, never averaged/upgraded), promote_architecture_candidate.py copies the sealed
candidate EXACT-BYTE to the canonical compat paths (PRD.md/arch_spec/mas) and refuses a tampered
candidate, the architecture gate domain re-asserts the machine-judgeable 0C/0H predicate, the
stage-artifact-check hook delegates to --validate-stage, and the ready-for-rtl handoff binding
(release_id+candidate_id+mas_set_id+mas_sha256) is schema-enforced when opened=true. MAIN()-RUNNER
(not pytest — the harness convention): `$BB_CAD_PYTHON .claude/tests/test_arch_h6_release.py`.

It asserts STRUCTURE + that the guards actually FIRE (negative cases), not just presence:
  A. schema — architecture_release_report is draft-07/additionalProperties:false; the handoff
     if/then makes opened=true require the full binding; a bad enum/missing binding is rejected;
  B. assemble — a clean 7-stage set → status pass, MIN grade, fan-in valid, promotion projected;
     a HIGH / tool_error / candidate-mismatch flips status fail (no promotion);
  C. validate-stage — a dedicated-schema report (static) validates; an envelope-only stage
     (contract) validates via projection; a bad-enum report is rejected (rc 1);
  D. promote — a clean candidate is promoted exact-byte to PRD.md/arch_spec/mas; fan-in-invalid,
     a tampered candidate, and a no-canonical-output candidate are each REFUSED with the typed reason;
  E. gate — bb-gate domain=architecture PASSes a 0C/0H static report, FAILs a 1-HIGH one;
  F. hook — bb-hook-architect-stage-artifact-check delegates: good→0, bad-enum→2 (set -e guarded);
  G. handoff — the release report binding round-trips (opened=true requires the full key).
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
HOOKS = ROOT / ".claude" / "hooks"
GATE = ROOT / ".claude" / "skills" / "_gate_common" / "gate_runner.py"
PYTHON = "/home/s8/Babel/.venv/bin/python"
ASM = str(SCRIPTS / "assemble_architecture_release.py")
PROMO = str(SCRIPTS / "promote_architecture_candidate.py")
SEAL = str(SCRIPTS / "architecture_candidate.py")

results: "list[tuple[str, bool, str]]" = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, bool(ok), detail))


def _run(args: "list[str]", cwd: "str | None" = None, stdin: "str | None" = None) -> "tuple[int, str]":
    env = dict(os.environ)
    env["CLAUDE_PROJECT_DIR"] = str(ROOT)
    env["BB_CAD_PYTHON"] = PYTHON
    p = subprocess.run(args, capture_output=True, text=True, env=env, cwd=cwd or str(ROOT), input=stdin)
    return p.returncode, (p.stdout + p.stderr)


def _stage_report(design: str, st: str, cid: str, **extra) -> dict:
    r = {"artifact_type": f"architecture_{st}_report", "design_name": design, "flow_id": "F1",
         "stage": st, "worker": f"bba-arch-{st}", "status": "pass",
         "evidence_grade": "mutation-demonstrated", "started_at": "2026-07-14T00:00:00Z",
         "ended_at": "2026-07-14T00:01:00Z",
         "input_ids": {"acir_id": "acir-1", "authority_set_id": "as-1",
                       "architecture_candidate_id": cid}}
    r.update(extra)
    return r


def _write_clean_reports(reports: Path, design: str, cid: str) -> None:
    """A clean 7-stage report set that fan-in accepts (0C/0H, reverse-coverage, owned obligation)."""
    reports.mkdir(parents=True, exist_ok=True)
    for s in ("contract", "prd", "module"):
        (reports / f"architecture_{s}_report.json").write_text(json.dumps(_stage_report(design, s, cid)))
    (reports / "architecture_system_report.json").write_text(json.dumps(
        _stage_report(design, "system", cid,
                      obligations=[{"obligation_id": "OB-1", "owner_stage": "pd", "blocking_stage": "synth"}])))
    (reports / "architecture_integration_report.json").write_text(json.dumps(
        _stage_report(design, "integration", cid, architecture_candidate_id=cid)))
    (reports / "architecture_static_report.json").write_text(json.dumps(
        _stage_report(design, "static", cid, architecture_candidate_id=cid,
                      gate_summary={"critical": 0, "high": 0, "reverse_coverage_all_pass": True,
                                    "gate_pass": True})))
    (reports / "architecture_review_report.json").write_text(json.dumps(
        _stage_report(design, "review", cid, architecture_candidate_id=cid, findings=[],
                      coverage_declaration={"byte_coverage_complete": True,
                                            "reverse_discovery_performed": True,
                                            "objects_read": 3, "objects_reviewed": 3,
                                            "manifest_object_count": 3,
                                            "unread_objects": [], "unchecked_objects": []})))
    # AC-G8 endpoint report (mandatory fan-in check, HV-ARCH-EP-01) — clean synthetic
    (reports / "architecture_endpoint_report.json").write_text(json.dumps({
        "artifact_type": "architecture_endpoint_report", "design_name": design, "flow_id": "F1",
        "stage": "static", "worker": "bba-arch-static", "status": "pass",
        "evidence_grade": "model-executed", "started_at": "2026-07-14T00:00:00Z",
        "ended_at": "2026-07-14T00:01:00Z", "architecture_candidate_id": cid,
        "endpoint_summary": {"critical": 0, "high": 0, "gate_pass": True,
                             "reverse_coverage_all_pass": True}, "findings": []}))


def _seal(tmp: Path, design: str) -> str:
    """Seal a candidate with mas/PRD/arch_spec from a staging area; return its candidate id."""
    stage = tmp / "stage"
    (stage / "mas").mkdir(parents=True)
    (stage / "arch_spec" / "ID").mkdir(parents=True)
    (stage / "mas" / "mas.json").write_text(json.dumps({"artifact_type": "mas", "mas_set_id": "MAS-1"}))
    (stage / "PRD.md").write_text("# PRD\n")
    (stage / "arch_spec" / "ID" / "x.yaml").write_text("id: X\n")
    contracts: "list[str]" = []
    for rel in ("mas/mas.json", "PRD.md", "arch_spec/ID/x.yaml"):
        contracts += ["--contract", str(stage / rel)]
    rc, out = _run([PYTHON, SEAL, "--root", str(tmp), "--design", design, "seal",
                    "--authority-set-id", "as-1", "--src-root", str(stage)] + contracts)
    try:
        return json.loads(out)["architecture_candidate_id"]
    except Exception:  # noqa: BLE001
        return "ARCH-C-0001"


# ---------------------------------------------------------------------------
# A. release_report schema + handoff if/then binding
# ---------------------------------------------------------------------------
def test_schema() -> None:
    import jsonschema
    p = SCHEMAS / "architecture_release_report.schema.json"
    check("schema.exists", p.is_file())
    if not p.is_file():
        return
    s = json.loads(p.read_text())
    check("schema.draft07", s.get("$schema", "").endswith("draft-07/schema#"))
    check("schema.additionalProperties_false", s.get("additionalProperties") is False)
    try:
        jsonschema.Draft7Validator.check_schema(s)
        check("schema.valid_metaschema", True)
    except Exception as e:  # noqa: BLE001
        check("schema.valid_metaschema", False, str(e)[:80])
    # handoff if/then: opened:true requires the full binding
    hs = s["properties"]["handoff"]
    hv = jsonschema.Draft7Validator(hs)
    check("schema.handoff.closed_ok", list(hv.iter_errors({"opened": False})) == [])
    check("schema.handoff.opened_needs_binding", len(list(hv.iter_errors({"opened": True}))) >= 1)
    full = {"opened": True, "architecture_release_id": "ARCH-R-0001",
            "architecture_candidate_id": "ARCH-C-0001", "mas_set_id": "MAS-1", "mas_sha256": "a" * 64}
    check("schema.handoff.opened_full_ok", list(hv.iter_errors(full)) == [])


# ---------------------------------------------------------------------------
# B. assemble aggregate (deterministic release verdict)
# ---------------------------------------------------------------------------
def test_assemble() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h6_asm_"))
    design = "demo"
    arch = tmp / "designs" / design / "architecture"
    cid = _seal(tmp, design)
    _write_clean_reports(arch / "reports", design, cid)

    rc, out = _run([PYTHON, ASM, "--root", str(tmp), "--design", design])
    try:
        j = json.loads(out)
    except Exception:  # noqa: BLE001
        j = {}
    check("assemble.clean_rc0", rc == 0, out[:120])
    check("assemble.clean_status_pass", j.get("status") == "pass", str(j.get("status")))
    check("assemble.clean_fanin_valid", j.get("valid") is True)
    check("assemble.clean_min_grade", j.get("evidence_grade") == "mutation-demonstrated",
          str(j.get("evidence_grade")))
    check("assemble.clean_integrity_match", j.get("candidate_integrity_match") is True)
    check("assemble.clean_promoted_count", j.get("promoted_output_count", 0) >= 1,
          str(j.get("promoted_output_count")))

    # MIN grade: drop one stage to inventory-only → whole release caps there
    (arch / "reports" / "architecture_module_report.json").write_text(json.dumps(
        _stage_report(design, "module", cid, evidence_grade="inventory-only")))
    rc, out = _run([PYTHON, ASM, "--root", str(tmp), "--design", design])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("assemble.min_grade_caps", j.get("evidence_grade") == "inventory-only",
          str(j.get("evidence_grade")))

    # a HIGH in static → fan-in invalid → status fail, no promotion
    _write_clean_reports(arch / "reports", design, cid)  # restore
    (arch / "reports" / "architecture_static_report.json").write_text(json.dumps(
        _stage_report(design, "static", cid, architecture_candidate_id=cid,
                      gate_summary={"critical": 0, "high": 1, "reverse_coverage_all_pass": True,
                                    "gate_pass": False})))
    rc, out = _run([PYTHON, ASM, "--root", str(tmp), "--design", design])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("assemble.high_status_fail", j.get("status") == "fail" and rc == 1, f"{j.get('status')}/{rc}")

    # tool_error in a stage → not a pass
    _write_clean_reports(arch / "reports", design, cid)
    (arch / "reports" / "architecture_module_report.json").write_text(json.dumps(
        _stage_report(design, "module", cid, status="tool_error")))
    rc, out = _run([PYTHON, ASM, "--root", str(tmp), "--design", design])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("assemble.toolerror_not_pass", j.get("status") != "pass", str(j.get("status")))

    # candidate-id mismatch across stages → REJECTED by strict discovery (HV-ARCH-REL-01).
    # This is now a HARD assembly refusal (MIXED_CANDIDATE) — stricter than the old status=fail:
    # a mixed report set never reaches fan-in / release-report emission at all.
    _write_clean_reports(arch / "reports", design, cid)
    (arch / "reports" / "architecture_review_report.json").write_text(json.dumps(
        _stage_report(design, "review", "ARCH-C-9999", architecture_candidate_id="ARCH-C-9999",
                      findings=[], coverage_declaration={"byte_coverage_complete": True,
                      "reverse_discovery_performed": True, "objects_read": 3, "objects_reviewed": 3,
                      "manifest_object_count": 3, "unread_objects": [], "unchecked_objects": []})))
    rc, out = _run([PYTHON, ASM, "--root", str(tmp), "--design", design])
    check("assemble.candidate_mismatch_fail",
          rc != 0 and ("MIXED_CANDIDATE" in out or "candidate" in out.lower()),
          f"rc={rc} out={out[:120]}")

    os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))


# ---------------------------------------------------------------------------
# C. --validate-stage delegation target
# ---------------------------------------------------------------------------
def test_validate_stage() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h6_vs_"))
    design = "demo"
    cid = "ARCH-C-0001"
    # envelope-only stage (contract has no dedicated schema) → projection validates
    cr = tmp / "architecture_contract_report.json"
    cr.write_text(json.dumps(_stage_report(design, "contract", cid)))
    rc, out = _run([PYTHON, ASM, "--validate-stage", str(cr)])
    check("vs.contract_envelope_ok", rc == 0, out[:120])
    # dedicated-schema stage (static) with the full required shape → validates
    sr = tmp / "architecture_static_report.json"
    sr.write_text(json.dumps(_stage_report(
        design, "static", cid, architecture_candidate_id=cid,
        check_evidence=[{"check_id": "AC-G1", "gate": "AC-G1", "status": "pass", "severity": "none",
                         "population_definition": "all modules", "population_discovered": 3,
                         "population_checked": 3, "reverse_coverage": "pass"}],
        gate_summary={"critical": 0, "high": 0, "reverse_coverage_all_pass": True, "gate_pass": True})))
    rc, out = _run([PYTHON, ASM, "--validate-stage", str(sr)])
    check("vs.static_dedicated_ok", rc == 0, out[:160])
    # bad enum → rejected (rc 1)
    br = tmp / "architecture_prd_report.json"
    rec = _stage_report(design, "prd", cid)
    rec["status"] = "green"
    br.write_text(json.dumps(rec))
    rc, out = _run([PYTHON, ASM, "--validate-stage", str(br)])
    check("vs.bad_enum_rejected", rc == 1, out[:120])
    os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))


# ---------------------------------------------------------------------------
# D. promote_architecture_candidate (exact-byte + typed refusals)
# ---------------------------------------------------------------------------
def test_promote() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h6_promo_"))
    design = "demo"
    arch = tmp / "designs" / design / "architecture"
    cid = _seal(tmp, design)
    _write_clean_reports(arch / "reports", design, cid)

    # 1. clean promote → exact-byte canonical compat paths
    rc, out = _run([PYTHON, PROMO, "--root", str(tmp), "--design", design, "--release-candidate-id", cid])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("promote.clean_rc0", rc == 0, out[:120])
    check("promote.clean_promoted", j.get("promoted") is True)
    for rel, want in (("mas/mas.json", '{"artifact_type": "mas", "mas_set_id": "MAS-1"}'),
                      ("PRD.md", "# PRD\n"), ("arch_spec/ID/x.yaml", "id: X\n")):
        fp = tmp / "designs" / design / rel
        check(f"promote.exact_byte.{rel}", fp.is_file() and fp.read_text() == want)

    # 2. fan-in invalid → refuse
    (arch / "reports" / "architecture_static_report.json").write_text(json.dumps(
        _stage_report(design, "static", cid, architecture_candidate_id=cid,
                      gate_summary={"critical": 1, "high": 0, "reverse_coverage_all_pass": True,
                                    "gate_pass": False})))
    rc, out = _run([PYTHON, PROMO, "--root", str(tmp), "--design", design, "--release-candidate-id", cid])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("promote.fanin_invalid_refused", rc == 1 and j.get("reason") == "FANIN_INVALID",
          f"{rc}/{j.get('reason')}")

    # 3. tampered candidate → refuse
    _write_clean_reports(arch / "reports", design, cid)  # restore fan-in
    sealed = arch / "candidates" / cid / "contract" / "mas" / "mas.json"
    sealed.write_text(json.dumps({"artifact_type": "mas", "tampered": True}))
    rc, out = _run([PYTHON, PROMO, "--root", str(tmp), "--design", design, "--release-candidate-id", cid])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("promote.tampered_refused", rc == 1 and j.get("reason") == "CANDIDATE_TAMPERED",
          f"{rc}/{j.get('reason')}")

    # 4. unknown candidate → hard error (SystemExit non-zero, not promoted)
    rc, out = _run([PYTHON, PROMO, "--root", str(tmp), "--design", design,
                    "--release-candidate-id", "ARCH-C-9999"])
    check("promote.unknown_candidate_errors", rc != 0)

    os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))


# ---------------------------------------------------------------------------
# E. bb-gate domain=architecture
# ---------------------------------------------------------------------------
def test_gate() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="arch_h6_gate_"))
    design = "demo"

    def static_report(critical: int, high: int) -> dict:
        return {"artifact_type": "architecture_static_report", "design_name": design,
                "flow_id": "F1", "stage": "static", "worker": "bba-arch-static", "status": "pass",
                "evidence_grade": "mutation-demonstrated", "started_at": "t", "ended_at": "t",
                "architecture_candidate_id": "ARCH-C-0001",
                "check_evidence": [{"check_id": "AC-G1", "population_definition": "all modules",
                                    "reverse_coverage": 1.0}],
                "gate_summary": {"critical": critical, "high": high, "gate_pass": critical == 0 and high == 0,
                                 "reverse_coverage_all_pass": True,
                                 "has_unknown_partial_toolerror": False,
                                 "candidate_identity_consistent": True}}

    good = tmp / "good_static.json"
    good.write_text(json.dumps(static_report(0, 0)))
    rc, out = _run([PYTHON, str(GATE), "architecture", str(good)])
    check("gate.clean_pass_rc0", rc == 0, out[:160])

    bad = tmp / "bad_static.json"
    bad.write_text(json.dumps(static_report(0, 1)))
    rc, out = _run([PYTHON, str(GATE), "architecture", str(bad)])
    check("gate.one_high_fail_rc1", rc == 1, out[:120])

    os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))


# ---------------------------------------------------------------------------
# F. stage-artifact-check hook delegates to --validate-stage (set -e guarded)
# ---------------------------------------------------------------------------
def test_hook_delegates() -> None:
    hook = str(HOOKS / "bb-hook-architect-stage-artifact-check.sh")
    tmp = Path(tempfile.mkdtemp(prefix="arch_h6_hook_"))

    def fire(rec: dict) -> int:
        f = tmp / "architecture_prd_report.json"
        f.write_text(json.dumps(rec))
        payload = json.dumps({"tool_name": "Write", "tool_input": {"file_path": str(f)}})
        rc, _ = _run(["bash", hook], stdin=payload)
        return rc

    check("hook.good_passes", fire(_stage_report("demo", "prd", "ARCH-C-0001")) == 0)
    bad = _stage_report("demo", "prd", "ARCH-C-0001")
    bad["status"] = "green"
    check("hook.bad_enum_blocked_exit2", fire(bad) == 2)
    os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))


# ---------------------------------------------------------------------------
# G. handoff binding round-trips through the full release report
# ---------------------------------------------------------------------------
def test_handoff_binding() -> None:
    import jsonschema
    s = json.loads((SCHEMAS / "architecture_release_report.schema.json").read_text())
    v = jsonschema.Draft7Validator(s)
    base = {"schema_version": "1.0", "artifact_type": "architecture_release_report",
            "design_name": "demo", "flow_id": "F1", "stage": "release", "worker": "bba-arch-release",
            "status": "pass", "evidence_grade": "mutation-demonstrated",
            "started_at": "t", "ended_at": "t", "architecture_candidate_id": "ARCH-C-0001"}
    opened_no_binding = dict(base, handoff={"opened": True})
    check("handoff.opened_without_binding_rejected", len(list(v.iter_errors(opened_no_binding))) >= 1)
    opened_full = dict(base, handoff={"opened": True, "architecture_release_id": "ARCH-R-0001",
                                      "architecture_candidate_id": "ARCH-C-0001",
                                      "mas_set_id": "MAS-1", "mas_sha256": "a" * 64})
    # (other top-level required fields may still be missing; assert the handoff sub-error is gone)
    errs = [e for e in v.iter_errors(opened_full) if list(e.absolute_path)[:1] == ["handoff"]]
    check("handoff.opened_with_binding_ok", errs == [], str([e.message for e in errs])[:120])


def _write_coverage_reports(reports: Path, design: str, cid: str, *,
                            checks_fail: int = 0, all_mut: bool = True,
                            review_high: int = 0) -> None:
    """A coverage-variant report set: coverage_static (gate_summary) + coverage_review."""
    cs_dir = reports / "coverage_static"
    cr_dir = reports / "coverage_review"
    cs_dir.mkdir(parents=True, exist_ok=True)
    cr_dir.mkdir(parents=True, exist_ok=True)
    (cs_dir / "architecture_static_report.json").write_text(json.dumps({
        "artifact_type": "architecture_static_report", "design_name": design, "flow_id": "F1",
        "stage": "static", "worker": "bba-arch-static", "status": "pass",
        "evidence_grade": "model-executed", "started_at": "2026-07-17T00:00:00Z",
        "ended_at": "2026-07-17T00:01:00Z",
        "gate_summary": {"checks_run": 10, "checks_pass": 10 - checks_fail,
                         "checks_fail": checks_fail, "mutations_run": 7, "mutations_caught": 7,
                         "all_mutations_caught": all_mut, "reverse_coverage_all_pass": True}}))
    findings = [{"finding_id": f"H{i}", "severity": "HIGH"} for i in range(review_high)]
    (cr_dir / "architecture_review_report.json").write_text(json.dumps({
        "artifact_type": "architecture_review_report", "design_name": design, "flow_id": "F1",
        "stage": "review", "worker": "bba-arch-review", "status": "pass",
        "evidence_grade": "independently-reviewed", "started_at": "2026-07-17T00:00:00Z",
        "ended_at": "2026-07-17T00:01:00Z", "findings": findings}))


def test_assemble_coverage_variant() -> None:
    """coverage_policy_successor release: coverage-scoped fan-in (no 7-stage, no mas bytes),
    lands in releases/ARCH-Rxxxx/, and rejects a non-clean static/review."""
    tmp = Path(tempfile.mkdtemp(prefix="arch_h6_cov_"))
    design = "demo"
    reports = tmp / "designs" / design / "architecture" / "reports"
    _write_coverage_reports(reports, design, "ARCH-C-0005")

    args = [PYTHON, ASM, "--root", str(tmp), "--design", design,
            "--release-kind", "coverage_policy_successor",
            "--candidate-id", "ARCH-C-0005", "--release-id", "ARCH-R-0003"]
    rc, out = _run(args)
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("cov.clean_rc0", rc == 0, out[:160])
    check("cov.clean_status_pass", j.get("status") == "pass", str(j.get("status")))
    check("cov.kind_tagged", j.get("release_kind") == "coverage_policy_successor")
    check("cov.no_mas_promotion", j.get("promotes_mas_bytes") is False)
    landed = (tmp / "designs" / design / "architecture" / "releases" / "ARCH-R-0003"
              / "architecture_release_report.json")
    check("cov.lands_in_releases_dir", landed.is_file(), str(landed))
    if landed.is_file():
        rep = json.loads(landed.read_text())
        import jsonschema
        schema = json.loads((SCHEMAS / "architecture_release_report.schema.json").read_text())
        try:
            jsonschema.Draft7Validator(schema).validate(rep)
            check("cov.report_schema_valid", True)
        except jsonschema.ValidationError as e:
            check("cov.report_schema_valid", False, e.message)

    # negative: a failing static check must reject
    _write_coverage_reports(reports, design, "ARCH-C-0005", checks_fail=1, all_mut=False)
    rc, out = _run(args)
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("cov.rejects_dirty_static", rc != 0 and j.get("status") == "fail",
          str(j.get("reasons")))

    # negative: a HIGH review finding must reject
    _write_coverage_reports(reports, design, "ARCH-C-0005", review_high=1)
    rc, out = _run(args)
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("cov.rejects_high_review", rc != 0 and j.get("status") == "fail",
          str(j.get("reasons")))


def main() -> int:
    print("ARCH-H6 release + promotion + gate + hooks + handoff-binding fixtures")
    test_schema()
    test_assemble()
    test_validate_stage()
    test_promote()
    test_gate()
    test_hook_delegates()
    test_handoff_binding()
    test_assemble_coverage_variant()

    passed = sum(1 for _, ok, _ in results if ok)
    for name, ok, detail in results:
        tag = "PASS" if ok else "FAIL"
        extra = f"  ({detail})" if (detail and not ok) else ""
        print(f"  [{tag}] {name}{extra}")
    total = len(results)
    print(f"\n{passed}/{total} H6 release guards fired as expected")
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
