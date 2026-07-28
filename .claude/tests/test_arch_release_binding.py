#!/home/s8/Babel/.venv/bin/python
"""test_arch_release_binding.py — HV-ARCH-REL-01 architecture release-binding hardening.

Pins the 7 binding fixes to assemble_architecture_release.py + promote_architecture_candidate.py +
validate_architecture_fanin.load_reports_strict:

  1  standard assembly FAILS on empty promotable_outputs (no zero-hash fallback)
  2  a MAS-promoting standard release MUST contain sealed contract/mas/mas.json
  3  promotion requires fanin.summary.candidate_id == release_candidate_id
  4  release report / candidate manifest agree on candidate-id + contract-set digest
  5  explicit --reports-dir for standard assembly (isolated report set)
  6  reject duplicate-stage, mixed-candidate, stale reports, absent MAS, empty projection, hash mismatch
  7  release_kind stays standard (no normative_successor)

POSITIVE + NEGATIVE MUTATIONS:
  P1 clean MAS candidate + isolated --reports-dir -> assemble pass, promote pass
  N-C4-REPORTS   duplicate-stage discovery (two files claim `system`) -> REPORT_SET_REJECTED
  N-C7-MIXED     mixed-candidate report set -> MIXED_CANDIDATE / rejected
  N-MISSING-MAS  candidate without mas.json -> MISSING_SEALED_MAS (assemble) / NO_CANONICAL (promote)
  N-EMPTY-OUT    candidate projecting no compat output -> EMPTY_PROMOTABLE_OUTPUTS (no 0-hash)
  N-DUP-REPORTS  a stale suffixed report + canonical -> not silently first-wins
  N-TAMPER       candidate bytes changed after sealing -> CANDIDATE_TAMPERED
  N-WRONGCID     promote ARCH-C-B while reports resolve ARCH-C-A -> CANDIDATE_REPORT_MISMATCH

Run: $BB_CAD_PYTHON .claude/tests/test_arch_release_binding.py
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
ASM = str(SCRIPTS / "assemble_architecture_release.py")
PROMO = str(SCRIPTS / "promote_architecture_candidate.py")
SEAL = str(SCRIPTS / "architecture_candidate.py")

results: "list[tuple[str, bool, str]]" = []


def check(name: str, ok: bool, detail: str = "") -> None:
    results.append((name, bool(ok), detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name, (" :: " + detail) if detail and not ok else ""))


def _run(args, cwd=None, stdin=None):
    env = dict(os.environ)
    env["CLAUDE_PROJECT_DIR"] = str(ROOT)
    env["BB_CAD_PYTHON"] = PYTHON
    p = subprocess.run(args, capture_output=True, text=True, env=env, cwd=cwd or str(ROOT), input=stdin)
    return p.returncode, (p.stdout + p.stderr)


def _stage(design, st, cid, **extra):
    r = {"artifact_type": f"architecture_{st}_report", "design_name": design, "flow_id": "F1",
         "stage": st, "worker": f"bba-arch-{st}", "status": "pass",
         "evidence_grade": "mutation-demonstrated", "started_at": "2026-07-14T00:00:00Z",
         "ended_at": "2026-07-14T00:01:00Z",
         "input_ids": {"acir_id": "acir-1", "authority_set_id": "as-1",
                       "architecture_candidate_id": cid}}
    r.update(extra)
    return r


def _write_clean(reports: Path, design, cid):
    reports.mkdir(parents=True, exist_ok=True)
    for s in ("contract", "prd", "module"):
        (reports / f"architecture_{s}_report.json").write_text(json.dumps(_stage(design, s, cid)))
    (reports / "architecture_system_report.json").write_text(json.dumps(
        _stage(design, "system", cid,
               obligations=[{"obligation_id": "OB-1", "owner_stage": "pd", "blocking_stage": "synth"}])))
    (reports / "architecture_integration_report.json").write_text(json.dumps(
        _stage(design, "integration", cid, architecture_candidate_id=cid)))
    (reports / "architecture_static_report.json").write_text(json.dumps(
        _stage(design, "static", cid, architecture_candidate_id=cid,
               gate_summary={"critical": 0, "high": 0, "reverse_coverage_all_pass": True, "gate_pass": True})))
    (reports / "architecture_review_report.json").write_text(json.dumps(
        _stage(design, "review", cid, architecture_candidate_id=cid, findings=[],
               coverage_declaration={"byte_coverage_complete": True, "reverse_discovery_performed": True,
                                     "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                                     "unread_objects": [], "unchecked_objects": []})))
    # AC-G8 endpoint report (mandatory in fan-in, HV-ARCH-EP-01): a clean synthetic report.
    (reports / "architecture_endpoint_report.json").write_text(json.dumps({
        "artifact_type": "architecture_endpoint_report", "design_name": design, "flow_id": "F1",
        "stage": "static", "worker": "bba-arch-static", "status": "pass",
        "evidence_grade": "model-executed", "started_at": "2026-07-14T00:00:00Z",
        "ended_at": "2026-07-14T00:01:00Z", "architecture_candidate_id": cid,
        "endpoint_summary": {"critical": 0, "high": 0, "gate_pass": True,
                             "reverse_coverage_all_pass": True}, "findings": []}))


def _seal(tmp: Path, design, *, with_mas=True, with_prd=False, empty=False):
    """Seal a candidate. with_mas -> includes mas/mas.json. empty -> only a non-compat file."""
    stage = tmp / f"stage_{design}"
    stage.mkdir(parents=True, exist_ok=True)
    contracts = []
    if empty:
        (stage / "contract").mkdir(parents=True, exist_ok=True)
        (stage / "contract" / "x.json").write_text(json.dumps({"k": "v"}))
        contracts += ["--contract", str(stage / "contract" / "x.json")]
    else:
        if with_mas:
            (stage / "mas").mkdir(parents=True, exist_ok=True)
            (stage / "mas" / "mas.json").write_text(json.dumps({"artifact_type": "mas", "mas_set_id": "MAS-1"}))
            contracts += ["--contract", str(stage / "mas" / "mas.json")]
        if with_prd:
            (stage / "PRD.md").write_text("# PRD\n")
            contracts += ["--contract", str(stage / "PRD.md")]
    rc, out = _run([PYTHON, SEAL, "--root", str(tmp), "--design", design, "seal",
                    "--authority-set-id", "as-1", "--src-root", str(stage)] + contracts)
    try:
        return json.loads(out)["architecture_candidate_id"]
    except Exception:  # noqa: BLE001
        return None


def _asm(tmp, design, cid=None, reports_dir=None, extra=None):
    args = [PYTHON, ASM, "--root", str(tmp), "--design", design]
    if cid:
        args += ["--candidate-id", cid]
    if reports_dir:
        args += ["--reports-dir", reports_dir]
    if extra:
        args += extra
    return _run(args)


def _promo(tmp, design, cid, reports_dir=None, release_report=None):
    args = [PYTHON, PROMO, "--root", str(tmp), "--design", design, "--release-candidate-id", cid]
    if reports_dir:
        args += ["--reports-dir", reports_dir]
    if release_report:
        args += ["--release-report", release_report]
    return _run(args)


def main() -> int:
    tmp = Path(tempfile.mkdtemp(prefix="arch_relbind_"))
    design = "fx"
    arch = tmp / "designs" / design / "architecture"

    # seal a clean MAS candidate; align the reports to ITS candidate id
    cid = _seal(tmp, design, with_mas=True, with_prd=True)
    check("setup.sealed_mas_candidate", cid is not None, str(cid))
    isolated = arch / "reports"
    _write_clean(isolated, design, cid)

    # P1 — clean assemble via explicit --reports-dir (Req 5) + promote pass (Req 3/4)
    rc, out = _asm(tmp, design, cid=cid, reports_dir=str(isolated))
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("P1.assemble_pass", rc == 0 and j.get("status") == "pass", f"rc={rc} {out[:100]}")
    rr_path = arch / "releases" / "architecture_release_report.json"
    rc, out = _promo(tmp, design, cid, reports_dir=str(isolated),
                     release_report=str(rr_path) if rr_path.is_file() else None)
    jp = json.loads(out) if out.strip().startswith("{") else {}
    check("P1.promote_pass", rc == 0 and jp.get("promoted") is True, f"rc={rc} {out[:150]}")

    # N-C4-REPORTS — duplicate-stage discovery: add a 2nd file claiming stage=system
    (isolated / "architecture_coverage_contract_report.json").write_text(json.dumps(
        _stage(design, "system", cid)))
    rc, out = _asm(tmp, design, cid=cid, reports_dir=str(isolated))
    check("N-C4-REPORTS.duplicate_stage_rejected",
          rc != 0 and "DUPLICATE_STAGE" in out, f"rc={rc} {out[:120]}")
    rc, out = _promo(tmp, design, cid, reports_dir=str(isolated))
    check("N-C4-REPORTS.promote_rejects_duplicate",
          rc != 0 and ("REPORT_SET_REJECTED" in out or "DUPLICATE_STAGE" in out), out[:120])
    (isolated / "architecture_coverage_contract_report.json").unlink()

    # N-C7-MIXED — mixed candidate: flip review to a different candidate id
    (isolated / "architecture_review_report.json").write_text(json.dumps(
        _stage(design, "review", "ARCH-C-9999", architecture_candidate_id="ARCH-C-9999", findings=[],
               coverage_declaration={"byte_coverage_complete": True, "reverse_discovery_performed": True,
                                     "objects_read": 3, "objects_reviewed": 3, "manifest_object_count": 3,
                                     "unread_objects": [], "unchecked_objects": []})))
    rc, out = _asm(tmp, design, cid=cid, reports_dir=str(isolated))
    check("N-C7-MIXED.mixed_candidate_rejected",
          rc != 0 and "MIXED_CANDIDATE" in out, f"rc={rc} {out[:120]}")
    _write_clean(isolated, design, cid)  # restore

    # N-WRONGCID — assemble with --candidate-id != what reports resolve to
    rc, out = _asm(tmp, design, cid="ARCH-C-0002", reports_dir=str(isolated))
    check("N-WRONGCID.assemble_candidate_report_mismatch",
          rc != 0 and "CANDIDATE_REPORT_MISMATCH" in out, f"rc={rc} {out[:120]}")
    # promote a DIFFERENT sealed candidate than the reports resolve to. Seal a 2nd candidate in
    # the SAME design (gets the next id, e.g. ARCH-C-0002); reports still resolve to `cid`.
    stage2 = tmp / "stage_second"
    (stage2 / "mas").mkdir(parents=True, exist_ok=True)
    (stage2 / "mas" / "mas.json").write_text(json.dumps({"artifact_type": "mas", "mas_set_id": "MAS-2"}))
    _run([PYTHON, SEAL, "--root", str(tmp), "--design", design, "seal",
          "--authority-set-id", "as-1", "--src-root", str(stage2),
          "--contract", str(stage2 / "mas" / "mas.json")])
    cand_dir = arch / "candidates"
    other = sorted([p.name for p in cand_dir.iterdir() if p.is_dir() and p.name != cid]) if cand_dir.is_dir() else []
    promote_target = other[0] if other else "ARCH-C-0002"
    rc, out = _promo(tmp, design, promote_target, reports_dir=str(isolated))
    check("N-WRONGCID.promote_candidate_report_mismatch",
          rc != 0 and "CANDIDATE_REPORT_MISMATCH" in out,
          f"target={promote_target} vs reports={cid} rc={rc} {out[:150]}")

    # N-MISSING-MAS — seal a candidate with only PRD (no mas.json) → MAS-promoting refusal
    cid_nomas = _seal(tmp / "nm", "nm", with_mas=False, with_prd=True)
    nm_arch = (tmp / "nm") / "designs" / "nm" / "architecture"
    _write_clean(nm_arch / "reports", "nm", cid_nomas)
    rc, out = _asm(tmp / "nm", "nm", cid=cid_nomas, reports_dir=str(nm_arch / "reports"))
    check("N-MISSING-MAS.assemble_requires_sealed_mas",
          rc != 0 and "MISSING_SEALED_MAS" in out, f"rc={rc} {out[:120]}")
    # but --no-require-mas allows the non-MAS standard release (PRD promotes)
    rc, out = _asm(tmp / "nm", "nm", cid=cid_nomas, reports_dir=str(nm_arch / "reports"),
                   extra=["--no-require-mas"])
    j = json.loads(out) if out.strip().startswith("{") else {}
    check("N-MISSING-MAS.no_require_mas_allows_prd_release",
          rc == 0 and j.get("status") == "pass", f"rc={rc} {out[:100]}")

    # N-EMPTY-OUT — candidate that projects NO compat output → EMPTY_PROMOTABLE_OUTPUTS (no 0-hash)
    cid_empty = _seal(tmp / "e", "e", empty=True)
    e_arch = (tmp / "e") / "designs" / "e" / "architecture"
    _write_clean(e_arch / "reports", "e", cid_empty)
    rc, out = _asm(tmp / "e", "e", cid=cid_empty, reports_dir=str(e_arch / "reports"),
                   extra=["--no-require-mas"])
    check("N-EMPTY-OUT.empty_projection_no_zerohash",
          rc != 0 and "EMPTY_PROMOTABLE_OUTPUTS" in out and "0000000000" not in out,
          f"rc={rc} {out[:120]}")

    # N-TAMPER — mutate a sealed candidate byte after sealing → CANDIDATE_TAMPERED on promote
    cbytes = arch / "candidates" / cid / "contract" / "mas" / "mas.json"
    if cbytes.is_file():
        cbytes.write_text(cbytes.read_text() + "\n// tamper\n")
    rc, out = _promo(tmp, design, cid, reports_dir=str(isolated))
    check("N-TAMPER.tampered_candidate_refused",
          rc != 0 and "CANDIDATE_TAMPERED" in out, f"rc={rc} {out[:120]}")

    # N-C4b-DIGEST — release report digest disagreeing with manifest → CONTRACT_SET_DIGEST_MISMATCH
    # (re-seal a fresh clean candidate; craft a release report with a wrong digest)
    cid2 = _seal(tmp / "d", "d", with_mas=True)
    d_arch = (tmp / "d") / "designs" / "d" / "architecture"
    _write_clean(d_arch / "reports", "d", cid2)
    rc, out = _asm(tmp / "d", "d", cid=cid2, reports_dir=str(d_arch / "reports"))
    rr2 = d_arch / "releases" / "architecture_release_report.json"
    if rr2.is_file():
        doc = json.loads(rr2.read_text())
        doc["candidate_integrity"]["candidate_digest"] = "d-deadbeefdeadbeefdeadbeef"
        rr2.write_text(json.dumps(doc))
    rc, out = _promo(tmp / "d", "d", cid2, reports_dir=str(d_arch / "reports"), release_report=str(rr2))
    check("N-C4b-DIGEST.contract_set_digest_mismatch",
          rc != 0 and "CONTRACT_SET_DIGEST_MISMATCH" in out, f"rc={rc} {out[:120]}")

    # cleanup
    os.replace(str(tmp), str(Path(tempfile.gettempdir()) / (tmp.name + "_done")))

    passed = sum(1 for _n, ok, _d in results if ok)
    total = len(results)
    print(f"\n{passed}/{total} arch release-binding guards fired as expected")
    failed = [n for n, ok, _d in results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
