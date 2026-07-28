#!/home/s8/Babel/.venv/bin/python
"""Deterministic, pytest-free fixture suite for the verification stage-report emitter
(assemble_verification_stage_report.py) and its downstream release chain
(build_release_flow_join.py -> fanin.py -> assemble_release.py).

Phase 3 of a harness-repair round. Proves the emitter earns PASS from measured evidence and
fails-closed on every non-terminal / stale / mismatched / escaping / caller-asserted state, and
that the release fan-in cannot reach `accepted` on an incomplete or disagreeing stage set.

Non-vacuity: N1/N7/N10/N12/N17 are PAIRED — the mutated field is rejected AND the same harness
with the field flipped back is accepted, proving the check discriminates.

Run: $BB_CAD_PYTHON .claude/tests/test_verif_stage_emitter.py
Exit 0 = every check behaved as expected; non-zero = a check regressed (real bug or expectation).
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PY = os.environ.get("BB_CAD_PYTHON", "/home/s8/Babel/.venv/bin/python")
VSCRIPTS = ROOT / ".claude" / "scripts" / "verification"

EMIT = VSCRIPTS / "assemble_verification_stage_report.py"
JOIN = VSCRIPTS / "build_release_flow_join.py"
FANIN = VSCRIPTS / "fanin.py"
RELEASE = VSCRIPTS / "assemble_release.py"

_results: list[tuple[str, bool, str]] = []
_tmpdirs: list[str] = []


def _check(name: str, ok: bool, detail: str = "") -> None:
    _results.append((name, ok, detail))
    print("  [%s] %s%s" % ("PASS" if ok else "FAIL", name,
                           (" :: " + detail) if detail and not ok else ""))


def _run(script: Path, *args: str):
    proc = subprocess.run([PY, str(script), *args], capture_output=True, text=True)
    return proc.returncode, proc.stdout, proc.stderr


def _mkdtemp() -> Path:
    d = tempfile.mkdtemp(prefix="verif_emit_")
    _tmpdirs.append(d)
    return Path(d)


# ── shared constants (mirror the working /tmp/pipeline_e2e.sh shapes) ───────────
CID = "RTL-C-0024"
DIGEST = "d-c4162082"
CAND_BLOCK = {"rtl_candidate_id": CID, "verif_candidate_id": "VER-C-1", "candidate_digest": DIGEST}
PROV = {"profile_id": "system-gpgpu-no-uvm", "plan_id": "PLAN1"}
PROFILE = {
    "profile_id": "system-gpgpu-no-uvm", "formal_required": True, "requires_tests": True,
    "coverage_targets": {"line": 90, "branch": 80, "toggle": 70},
}

# stage -> (canonical run-root subdir, default valid metrics, default qualifications, extra top-level)
STAGE_DIR = {
    "contract": "contract", "env": "env", "test_package": "test_package",
    "dynamic": "regression", "formal": "formal", "coverage": "coverage",
}


def _default_metrics(stage: str) -> dict:
    return {
        "contract": {"requirement_map_complete": True, "work_package_count": 6,
                     "profile_id": "system-gpgpu-no-uvm"},
        "env": {"backends": [{"name": "verilator", "smoke_status": "passed"}],
                "imc_available": False},
        "test_package": {"package_id": "WP1", "checkers_present": True,
                         "coverage_model_enumerated": True, "compile_status": "pass",
                         "lint_status": "pass"},
        "dynamic": {"job_count": 2, "jobs_passed": 2, "jobs_failed": 0, "jobs_not_run": 0},
        "formal": {"must_prove_total": 3, "must_prove_proven": 3, "cover_total": 0,
                   "cover_covered": 0, "undetermined": 0, "vacuous": 0, "falsified": 0},
        "coverage": {"metric_ledger_ref": "coverage/coverage_metric_ledger.json",
                     "critical_holes": 0},
    }[stage]


def _default_quals(stage: str) -> dict:
    return {
        "contract": {"contract_bound": True},
        "env": {"verilator_qualified": True},
        "test_package": {"packages_built": True},
        "dynamic": {}, "formal": {}, "coverage": {},
    }[stage]


def _evidence(stage: str, *, metrics: dict | None = None, quals: dict | None = None,
              cand: dict | None = None, observed: str = "passed",
              extra: dict | None = None) -> dict:
    ev = {
        "design_name": "gpgpu_chiplets", "flow_id": "VERIF-x", "run_tag": "run-e2e",
        "candidate": CAND_BLOCK if cand is None else cand,
        "provenance": PROV, "observed_status": observed,
        "engine": {"requested": "verilator", "actual": "verilator"},
        "qualifications": _default_quals(stage) if quals is None else quals,
        "metrics": _default_metrics(stage) if metrics is None else metrics,
        "attempt": {"stage_attempt": 1, "verif_iteration": 1},
    }
    if stage == "coverage":
        ev["axis_values"] = {"line": 95, "branch": 85, "toggle": 75}
    if extra:
        ev.update(extra)
    return ev


def _write_manifest(root: Path, cid: str = CID, digest: str = DIGEST) -> Path:
    m = root / "cand" / "manifest.json"
    m.parent.mkdir(parents=True, exist_ok=True)
    m.write_text(json.dumps({"candidate_id": cid, "candidate_digest": digest,
                             "sources": [{"path": "a.sv"}]}))
    return m


def _write_profile(root: Path, profile: dict | None = None) -> Path:
    p = root / "profile.json"
    p.write_text(json.dumps(profile if profile is not None else PROFILE))
    return p


def _emit(stage: str, run_root: Path, manifest: Path, profile: Path, evidence: dict,
          out: Path | None = None):
    """Emit one stage. Returns (rc, parsed_dict). parsed_dict is stdout JSON on rc==0 or
    stderr JSON on rc==2; {} if unparseable (e.g. argparse usage error)."""
    ev_path = run_root / f"ev_{stage}.json"
    ev_path.parent.mkdir(parents=True, exist_ok=True)
    ev_path.write_text(json.dumps(evidence))
    if out is None:
        out = run_root / STAGE_DIR[stage] / f"verif_{stage}_report.json"
    rc, so, se = _run(EMIT, "--stage", stage, "--evidence", str(ev_path),
                      "--run-root", str(run_root), "--candidate-manifest", str(manifest),
                      "--profile", str(profile), "--out", str(out))
    parsed: dict = {}
    for blob in (so, se):
        blob = blob.strip()
        if blob:
            try:
                parsed = json.loads(blob)
                break
            except json.JSONDecodeError:
                continue
    return rc, parsed


def _emit_all(run_root: Path, manifest: Path, profile: Path,
              overrides: dict | None = None) -> dict:
    """Emit all 6 stages with defaults, applying per-stage evidence overrides. Returns
    {stage: (rc, parsed)}. `overrides` maps stage -> (evidence dict | manifest Path)."""
    overrides = overrides or {}
    out: dict = {}
    for stage in ("contract", "env", "test_package", "dynamic", "formal", "coverage"):
        man = manifest
        ev = _evidence(stage)
        ovr = overrides.get(stage)
        if isinstance(ovr, tuple):
            ev_ovr, man_ovr = ovr
            if ev_ovr is not None:
                ev = ev_ovr
            if man_ovr is not None:
                man = man_ovr
        elif isinstance(ovr, dict):
            ev = ovr
        out[stage] = _emit(stage, run_root, man, profile, ev)
    return out


def _build_support(run_root: Path, *, closed=True, drop_coverage_report=False) -> None:
    """Write the fan-in support inputs (regression manifest, ledgers, closure, formal flow)."""
    rr = run_root
    (rr / "regression" / "regression_manifest.json").write_text(json.dumps(
        {"jobs": [{"job_id": "J1", "authoritative_verdict": "pass", "package": "WP1"},
                  {"job_id": "J2", "authoritative_verdict": "pass", "package": "WP1"}]}))
    (rr / "coverage" / "coverage_metric_ledger.json").write_text(json.dumps({"metrics": []}))
    reqs = [{"id": "SYS-001", "closed": True}]
    if not closed:
        reqs.append({"id": "SYS-002", "closed": False})
    (rr / "coverage" / "requirement_closure.json").write_text(
        json.dumps({"requirements": reqs}))
    (rr / "formal" / "fanin_flow.json").write_text(json.dumps(
        {"formal_results": [], "expected_partitions": [], "must_prove_ids": []}))
    if drop_coverage_report:
        cov = rr / "coverage" / "verif_coverage_report.json"
        if cov.is_file():
            cov.unlink()


def _join_and_fanin(run_root: Path, manifest: Path, profile: Path):
    """Run flow-join then fanin. Returns (join_rc, fanin_rc, fanin_dict). fanin_dict={} if
    join crashed / produced no joined file."""
    joined = run_root / "joined_flow.json"
    jrc, _so, _se = _run(JOIN, "--run-root", str(run_root), "--profile", str(profile),
                         "--candidate-manifest", str(manifest), "--out", str(joined))
    if jrc != 0 or not joined.is_file():
        return jrc, None, {}
    frc, fso, _fse = _run(FANIN, "--flow-json", str(joined))
    try:
        fd = json.loads(fso)
    except json.JSONDecodeError:
        fd = {}
    return jrc, frc, fd


def _validates(report: dict, artifact_type: str) -> bool:
    """Validate an emitted report against its stage schema (envelope spliced inline)."""
    import jsonschema
    sdir = ROOT / ".claude" / "schemas"
    schema = json.loads((sdir / f"{artifact_type}.schema.json").read_text())
    if "allOf" in schema:
        env = json.loads((sdir / "verif_stage_envelope.schema.json").read_text())
        schema["allOf"] = [env if isinstance(a, dict) and str(a.get("$ref", "")).endswith(
            "verif_stage_envelope.schema.json") else a for a in schema["allOf"]]
    try:
        jsonschema.Draft7Validator(schema).validate(report)
        return True
    except jsonschema.ValidationError:
        return False


# ══════════════════════════════ POSITIVE ══════════════════════════════════════
def test_p1_all_stages_pass() -> None:
    """P1: each of the 6 registered stages, given valid evidence, emits rc=0, schema-valid,
    status=passed."""
    for stage in ("contract", "env", "test_package", "dynamic", "formal", "coverage"):
        root = _mkdtemp()
        rr = root / "runs" / "run-e2e"
        man = _write_manifest(root)
        prof = _write_profile(root)
        out = rr / STAGE_DIR[stage] / f"verif_{stage}_report.json"
        rc, parsed = _emit(stage, rr, man, prof, _evidence(stage), out)
        report = json.loads(out.read_text()) if out.is_file() else {}
        at = f"verif_{stage}_report"
        _check(f"P1_{stage}_rc0_passed",
               rc == 0 and parsed.get("status") == "passed"
               and report.get("status") == "passed",
               f"rc={rc} status={parsed.get('status')}")
        _check(f"P1_{stage}_schema_valid",
               bool(report) and _validates(report, at))


def test_p2_idempotent() -> None:
    """P2: identical inputs reproduce an identical output sha256 (run twice, compare)."""
    root = _mkdtemp()
    rr = root / "runs" / "run-e2e"
    man = _write_manifest(root)
    prof = _write_profile(root)
    ev = _evidence("dynamic")
    rc1, p1 = _emit("dynamic", rr, man, prof, ev)
    rc2, p2 = _emit("dynamic", rr, man, prof, ev)
    _check("P2_idempotent_same_sha",
           rc1 == 0 and rc2 == 0 and p1.get("out_sha256") == p2.get("out_sha256")
           and bool(p1.get("out_sha256")),
           f"{p1.get('out_sha256')} vs {p2.get('out_sha256')}")


def test_p3_full_pipeline() -> None:
    """P3: emit 6 stages -> flow-join -> fanin valid:true (rc=0) -> assemble_release accepted."""
    root = _mkdtemp()
    rr = root / "runs" / "run-e2e"
    man = _write_manifest(root)
    prof = _write_profile(root)
    emits = _emit_all(rr, man, prof)
    all_emit_ok = all(rc == 0 and p.get("status") == "passed" for rc, p in emits.values())
    _check("P3_all_stages_emitted_passed", all_emit_ok,
           str({s: (rc, p.get("status")) for s, (rc, p) in emits.items()}))
    _build_support(rr)
    jrc, frc, fd = _join_and_fanin(rr, man, prof)
    _check("P3_fanin_valid", jrc == 0 and frc == 0 and fd.get("valid") is True,
           f"join_rc={jrc} fanin_rc={frc} valid={fd.get('valid')} reasons={fd.get('reasons')}")
    joined = rr / "joined_flow.json"
    rrc, rso, _rse = _run(RELEASE, "--flow-json", str(joined),
                          "--out", str(rr / "verif_release_report.json"))
    try:
        rep = json.loads(rso)
    except json.JSONDecodeError:
        rep = {}
    _check("P3_release_accepted",
           rrc == 0 and rep.get("promotion") == "accepted" and rep.get("status") == "passed",
           f"rc={rrc} promotion={rep.get('promotion')} status={rep.get('status')}")


# ══════════════════════════════ NEGATIVE (emitter) ════════════════════════════
def _fresh():
    root = _mkdtemp()
    rr = root / "runs" / "run-e2e"
    return root, rr, _write_manifest(root), _write_profile(root)


def test_n1_dynamic_jobs_failed() -> None:
    """N1 (paired): jobs_failed>0 -> status=failed; flip back -> passed."""
    root, rr, man, prof = _fresh()
    m = {"job_count": 2, "jobs_passed": 1, "jobs_failed": 1, "jobs_not_run": 0}
    rc, p = _emit("dynamic", rr, man, prof, _evidence("dynamic", metrics=m))
    _check("N1_mutant_rejected", rc == 0 and p.get("status") == "failed",
           f"rc={rc} status={p.get('status')}")
    root2, rr2, man2, prof2 = _fresh()
    rc2, p2 = _emit("dynamic", rr2, man2, prof2, _evidence("dynamic"))
    _check("N1_control_passes", rc2 == 0 and p2.get("status") == "passed",
           f"rc={rc2} status={p2.get('status')}")


def test_n2_caller_asserted_verdict() -> None:
    """N2: claimed_status:passed over a failed metric set -> rc=2 CALLER_ASSERTED_VERDICT."""
    root, rr, man, prof = _fresh()
    m = {"job_count": 2, "jobs_passed": 1, "jobs_failed": 1, "jobs_not_run": 0}
    ev = _evidence("dynamic", metrics=m, extra={"claimed_status": "passed"})
    rc, p = _emit("dynamic", rr, man, prof, ev)
    _check("N2_caller_asserted_rejected",
           rc == 2 and p.get("code") == "CALLER_ASSERTED_VERDICT",
           f"rc={rc} code={p.get('code')}")


def test_n3_candidate_id_mismatch() -> None:
    """N3: evidence rtl_candidate_id != sealed manifest -> rc=2 CANDIDATE_MISMATCH."""
    root, rr, man, prof = _fresh()
    cand = dict(CAND_BLOCK, rtl_candidate_id="RTL-C-9999")
    rc, p = _emit("dynamic", rr, man, prof, _evidence("dynamic", cand=cand))
    _check("N3_candidate_id_mismatch_rejected",
           rc == 2 and p.get("code") == "CANDIDATE_MISMATCH", f"rc={rc} code={p.get('code')}")


def test_n4_candidate_digest_mismatch() -> None:
    """N4: candidate_digest mismatch -> rc=2 CANDIDATE_MISMATCH."""
    root, rr, man, prof = _fresh()
    cand = dict(CAND_BLOCK, candidate_digest="d-DEADBEEF")
    rc, p = _emit("dynamic", rr, man, prof, _evidence("dynamic", cand=cand))
    _check("N4_candidate_digest_mismatch_rejected",
           rc == 2 and p.get("code") == "CANDIDATE_MISMATCH", f"rc={rc} code={p.get('code')}")


def test_n5_evidence_hash_mismatch() -> None:
    """N5: declared output whose on-disk bytes != declared sha256 -> rc=2 EVIDENCE_HASH_MISMATCH."""
    root, rr, man, prof = _fresh()
    art = rr / "regression" / "artifact.log"
    art.parent.mkdir(parents=True, exist_ok=True)
    art.write_text("real bytes")
    bad = "0" * 64
    ev = _evidence("dynamic", extra={"outputs": [{"path": str(art), "sha256": bad}]})
    rc, p = _emit("dynamic", rr, man, prof, ev)
    _check("N5_hash_mismatch_rejected",
           rc == 2 and p.get("code") == "EVIDENCE_HASH_MISMATCH", f"rc={rc} code={p.get('code')}")


def test_n6_evidence_missing_input() -> None:
    """N6: declared input that doesn't exist -> rc=2 EVIDENCE_MISSING."""
    root, rr, man, prof = _fresh()
    rr.mkdir(parents=True, exist_ok=True)
    missing = rr / "regression" / "nope.log"
    ev = _evidence("dynamic", extra={"inputs": [{"path": str(missing), "sha256": "a" * 64}]})
    rc, p = _emit("dynamic", rr, man, prof, ev)
    _check("N6_missing_input_rejected",
           rc == 2 and p.get("code") == "EVIDENCE_MISSING", f"rc={rc} code={p.get('code')}")


def test_n7_formal_undetermined() -> None:
    """N7 (paired): must_prove_proven < total (undetermined>0) -> blocked; flip back -> passed."""
    root, rr, man, prof = _fresh()
    m = {"must_prove_total": 3, "must_prove_proven": 2, "cover_total": 0, "cover_covered": 0,
         "undetermined": 1, "vacuous": 0, "falsified": 0}
    rc, p = _emit("formal", rr, man, prof, _evidence("formal", metrics=m))
    _check("N7_mutant_rejected",
           rc == 0 and p.get("status") == "blocked", f"rc={rc} status={p.get('status')}")
    root2, rr2, man2, prof2 = _fresh()
    rc2, p2 = _emit("formal", rr2, man2, prof2, _evidence("formal"))
    _check("N7_control_passes",
           rc2 == 0 and p2.get("status") == "passed", f"rc={rc2} status={p2.get('status')}")


def test_n8_formal_falsified() -> None:
    """N8: must_prove_falsified>0 -> status=failed with functional-defect label.

    HV-FORMAL-RECON-01 (2026-07-25): the verdict logic now distinguishes must-prove CEX
    (real RTL defect -> failed/rtl-needs-fix) from diagnostic-only CEX (verification-owned
    debt -> blocked/verif-needs-fix). The N8 test continues to verify the must-prove path.
    """
    root, rr, man, prof = _fresh()
    m = {"must_prove_total": 3, "must_prove_proven": 2, "cover_total": 0, "cover_covered": 0,
         "undetermined": 0, "vacuous": 0, "falsified": 1, "must_prove_falsified": 1}
    rc, p = _emit("formal", rr, man, prof, _evidence("formal", metrics=m))
    status = p.get("status")
    reasons = p.get("verdict_reasons", []) or []
    has_fd = any("functional defect" in r for r in reasons)
    _check("N8_must_prove_falsified_failed",
           rc == 0 and status == "failed" and has_fd,
           f"rc={rc} status={status} reasons={reasons}")


def test_n8a_diagnostic_falsified_blocked() -> None:
    """N8a: falsified>0 with must_prove_falsified=0 -> status=blocked (verification-owned debt).

    This is the positive discrimination added by HV-FORMAL-RECON-01: diagnostic/second-order
    property CEX (where must_prove tag is false) route to verif-needs-fix, NOT rtl-needs-fix.
    The round is still blocked (release cannot pass), but the typed reason and route differ.
    Mutation: if the verdict logic regresses to treating any falsified>0 as failed/functional
    defect, this test fails (status would be "failed" with "functional defect" in reasons).
    """
    root, rr, man, prof = _fresh()
    m = {"must_prove_total": 3, "must_prove_proven": 3, "cover_total": 0, "cover_covered": 0,
         "undetermined": 0, "vacuous": 0, "falsified": 4, "must_prove_falsified": 0}
    rc, p = _emit("formal", rr, man, prof, _evidence("formal", metrics=m))
    status = p.get("status")
    reasons = p.get("verdict_reasons", []) or []
    has_fd = any("functional defect" in r for r in reasons)
    has_verif_debt = any("verification-owned" in r for r in reasons)
    _check("N8a_diagnostic_falsified_blocked_not_failed",
           rc == 0 and status == "blocked" and not has_fd and has_verif_debt,
           f"rc={rc} status={status} reasons={reasons}")


def test_n8b_must_prove_conservation_broken() -> None:
    """N8b: must_prove_proven > must_prove_total is impossible and must be caught.

    This is the second invariant added by HV-FORMAL-RECON-01: the prior round's
    16/13 (mpp>mpt) was hand-authored into the metrics block; the verdict logic now
    emits a conservation-broken reason instead of passing silently.
    """
    root, rr, man, prof = _fresh()
    m = {"must_prove_total": 13, "must_prove_proven": 16, "cover_total": 0, "cover_covered": 0,
         "undetermined": 0, "vacuous": 0, "falsified": 0, "must_prove_falsified": 0}
    rc, p = _emit("formal", rr, man, prof, _evidence("formal", metrics=m))
    status = p.get("status")
    reasons = p.get("verdict_reasons", []) or []
    has_conservation_msg = any("conservation broken" in r for r in reasons)
    _check("N8b_conservation_broken_blocked",
           rc == 0 and status == "blocked" and has_conservation_msg,
           f"rc={rc} status={status} reasons={reasons}")


def test_n9_formal_timeout() -> None:
    """N9: timeout evidence -> status=blocked, never passed."""
    root, rr, man, prof = _fresh()
    ev = _evidence("formal", extra={"timeout": True})
    rc, p = _emit("formal", rr, man, prof, ev)
    _check("N9_timeout_blocked",
           rc == 0 and p.get("status") == "blocked" and p.get("status") != "passed",
           f"rc={rc} status={p.get('status')}")


def test_n10_coverage_below_threshold() -> None:
    """N10 (paired): toggle 41 < 70 -> blocked; flip back to 75 -> passed."""
    root, rr, man, prof = _fresh()
    ev = _evidence("coverage")
    ev["axis_values"] = {"line": 95, "branch": 85, "toggle": 41}
    rc, p = _emit("coverage", rr, man, prof, ev)
    _check("N10_mutant_rejected",
           rc == 0 and p.get("status") == "blocked", f"rc={rc} status={p.get('status')}")
    root2, rr2, man2, prof2 = _fresh()
    rc2, p2 = _emit("coverage", rr2, man2, prof2, _evidence("coverage"))
    _check("N10_control_passes",
           rc2 == 0 and p2.get("status") == "passed", f"rc={rc2} status={p2.get('status')}")


def test_n11_coverage_critical_holes() -> None:
    """N11: critical_holes>0 -> status=blocked."""
    root, rr, man, prof = _fresh()
    m = {"metric_ledger_ref": "coverage/coverage_metric_ledger.json", "critical_holes": 2}
    rc, p = _emit("coverage", rr, man, prof, _evidence("coverage", metrics=m))
    _check("N11_critical_holes_blocked",
           rc == 0 and p.get("status") == "blocked", f"rc={rc} status={p.get('status')}")


def test_n12_dynamic_zero_jobs() -> None:
    """N12 (paired): job_count==0 while profile.requires_tests -> failed (all([]) not a pass);
    flip to real jobs -> passed."""
    root, rr, man, prof = _fresh()
    m = {"job_count": 0, "jobs_passed": 0, "jobs_failed": 0, "jobs_not_run": 0}
    rc, p = _emit("dynamic", rr, man, prof, _evidence("dynamic", metrics=m))
    _check("N12_mutant_rejected",
           rc == 0 and p.get("status") == "failed", f"rc={rc} status={p.get('status')}")
    root2, rr2, man2, prof2 = _fresh()
    rc2, p2 = _emit("dynamic", rr2, man2, prof2, _evidence("dynamic"))
    _check("N12_control_passes",
           rc2 == 0 and p2.get("status") == "passed", f"rc={rc2} status={p2.get('status')}")


def test_n13_path_escape() -> None:
    """N13: output path resolving outside run-root -> rc=2 PATH_ESCAPE."""
    root, rr, man, prof = _fresh()
    rr.mkdir(parents=True, exist_ok=True)
    rc, so, se = _run(EMIT, "--stage", "dynamic",
                      "--evidence", str(_write_ev(rr, "dynamic")),
                      "--run-root", str(rr), "--candidate-manifest", str(man),
                      "--profile", str(prof), "--out", "/etc/passwd")
    try:
        p = json.loads(se.strip() or so.strip())
    except json.JSONDecodeError:
        p = {}
    _check("N13_path_escape_rejected",
           rc == 2 and p.get("code") == "PATH_ESCAPE", f"rc={rc} code={p.get('code')}")


def _write_ev(rr: Path, stage: str, ev: dict | None = None) -> Path:
    rr.mkdir(parents=True, exist_ok=True)
    path = rr / f"ev_{stage}.json"
    path.write_text(json.dumps(ev if ev is not None else _evidence(stage)))
    return path


def test_n14_unknown_stage_and_schema_invalid() -> None:
    """N14a: unknown --stage bogus -> argparse rc=2. N14b: evidence whose metrics don't
    satisfy the stage schema (formal metrics under --stage coverage) -> rc=2 SCHEMA_INVALID."""
    root, rr, man, prof = _fresh()
    rr.mkdir(parents=True, exist_ok=True)
    rc, so, se = _run(EMIT, "--stage", "bogus", "--evidence", str(_write_ev(rr, "dynamic")),
                      "--run-root", str(rr), "--candidate-manifest", str(man),
                      "--profile", str(prof), "--out", str(rr / "x.json"))
    _check("N14a_unknown_stage_argparse_rejects", rc == 2, f"rc={rc}")
    # coverage evidence carrying passing verdict but metrics missing required coverage keys.
    # Use metrics that satisfy compute_verdict's coverage branch minimally (critical_holes ok)
    # but omit metric_ledger_ref -> schema requires it -> SCHEMA_INVALID.
    ev = _evidence("coverage", metrics={"critical_holes": 0})
    rc2, p2 = _emit("coverage", rr, man, prof, ev)
    _check("N14b_schema_invalid_rejected",
           rc2 == 2 and p2.get("code") == "SCHEMA_INVALID", f"rc={rc2} code={p2.get('code')}")


def test_n15_missing_envelope_field() -> None:
    """N15: drop mandatory envelope field design_name -> rc=2 (EVIDENCE_FIELD_MISSING/SCHEMA_INVALID)."""
    root, rr, man, prof = _fresh()
    ev = _evidence("dynamic")
    del ev["design_name"]
    rc, p = _emit("dynamic", rr, man, prof, ev)
    _check("N15_missing_envelope_field_rejected",
           rc == 2 and p.get("code") in ("EVIDENCE_FIELD_MISSING", "SCHEMA_INVALID"),
           f"rc={rc} code={p.get('code')}")


def test_n16_evidence_list_arity() -> None:
    """N16: --evidence-list naming 0 or 2 files -> rc=2 EVIDENCE_LIST_ARITY."""
    root, rr, man, prof = _fresh()
    rr.mkdir(parents=True, exist_ok=True)
    ev1 = _write_ev(rr, "dynamic")
    ev2 = _write_ev(rr / "b", "dynamic")
    for label, lines in (("zero", ""), ("two", f"{ev1}\n{ev2}\n")):
        lf = rr / f"list_{label}.txt"
        lf.write_text(lines)
        rc, so, se = _run(EMIT, "--stage", "dynamic", "--evidence-list", str(lf),
                          "--run-root", str(rr), "--candidate-manifest", str(man),
                          "--profile", str(prof), "--out", str(rr / "regression" / "o.json"))
        try:
            p = json.loads(se.strip() or so.strip())
        except json.JSONDecodeError:
            p = {}
        _check(f"N16_evidence_list_arity_{label}_rejected",
               rc == 2 and p.get("code") == "EVIDENCE_LIST_ARITY",
               f"rc={rc} code={p.get('code')}")


# ══════════════════════════════ NEGATIVE (fan-in / release) ═══════════════════
def test_n17_incomplete_terminal_stage_set() -> None:
    """N17 (paired): a run-root MISSING the coverage report -> flow-join raises (required stage
    missing) OR fanin invalid; pipeline never reaches accepted. Control: coverage present ->
    fanin valid + release accepted."""
    # mutant: drop coverage report
    root, rr, man, prof = _fresh()
    _emit_all(rr, man, prof)
    _build_support(rr, drop_coverage_report=True)
    jrc, frc, fd = _join_and_fanin(rr, man, prof)
    joined = rr / "joined_flow.json"
    reached_pass = False
    if joined.is_file():
        rrc, rso, _ = _run(RELEASE, "--flow-json", str(joined), "--out", str(rr / "rel.json"))
        try:
            reached_pass = json.loads(rso).get("promotion") == "accepted"
        except json.JSONDecodeError:
            reached_pass = False
    _check("N17_mutant_rejected",
           (jrc != 0 or fd.get("valid") is False) and not reached_pass,
           f"join_rc={jrc} fanin_valid={fd.get('valid')} reached_pass={reached_pass}")
    # control: coverage present
    root2, rr2, man2, prof2 = _fresh()
    _emit_all(rr2, man2, prof2)
    _build_support(rr2)
    jrc2, frc2, fd2 = _join_and_fanin(rr2, man2, prof2)
    _check("N17_control_passes",
           jrc2 == 0 and frc2 == 0 and fd2.get("valid") is True,
           f"join_rc={jrc2} fanin_rc={frc2} valid={fd2.get('valid')}")


def test_n18_stale_stage_candidate() -> None:
    """N18: one stage report carries a different rtl_candidate_id -> fanin valid:false
    (candidate agreement fails). Point env at a different manifest."""
    root, rr, man, prof = _fresh()
    alt_man = root / "cand2" / "manifest.json"
    alt_man.parent.mkdir(parents=True, exist_ok=True)
    alt_man.write_text(json.dumps({"candidate_id": "RTL-C-0099",
                                   "candidate_digest": "d-99999999",
                                   "sources": [{"path": "a.sv"}]}))
    alt_cand = dict(CAND_BLOCK, rtl_candidate_id="RTL-C-0099", candidate_digest="d-99999999")
    emits = _emit_all(rr, man, prof, overrides={
        "env": (_evidence("env", cand=alt_cand), alt_man)})
    env_ok = emits["env"][0] == 0 and emits["env"][1].get("status") == "passed"
    _build_support(rr)
    jrc, frc, fd = _join_and_fanin(rr, man, prof)
    checks = fd.get("checks", {}) if fd else {}
    rc_agree = checks.get("rtl_candidate_id_agreement", {}).get("pass")
    _check("N18_stale_candidate_fanin_invalid",
           env_ok and jrc == 0 and fd.get("valid") is False and rc_agree is False,
           f"env_ok={env_ok} join_rc={jrc} valid={fd.get('valid')} rc_agree={rc_agree}")


def test_n19_requirement_closure_conservation() -> None:
    """N19: requirement_closure with closed<total -> release NOT accepted (requirement_closure
    dimension fail)."""
    root, rr, man, prof = _fresh()
    _emit_all(rr, man, prof)
    _build_support(rr, closed=False)
    jrc, frc, fd = _join_and_fanin(rr, man, prof)
    joined = rr / "joined_flow.json"
    accepted = False
    rc_dim = None
    if joined.is_file():
        rrc, rso, _ = _run(RELEASE, "--flow-json", str(joined), "--out", str(rr / "rel.json"))
        try:
            rep = json.loads(rso)
            accepted = rep.get("promotion") == "accepted"
            rc_dim = (rep.get("dimensions", {}) or {}).get("requirement_closure")
        except json.JSONDecodeError:
            pass
    _check("N19_requirement_closure_not_accepted",
           not accepted and rc_dim != "pass",
           f"accepted={accepted} requirement_closure_dim={rc_dim} fanin_valid={fd.get('valid')}")


# ══════════════════════════════ runner ════════════════════════════════════════
def main() -> int:
    print("verification stage-report emitter fixtures\n")
    try:
        test_p1_all_stages_pass()
        test_p2_idempotent()
        test_p3_full_pipeline()
        test_n1_dynamic_jobs_failed()
        test_n2_caller_asserted_verdict()
        test_n3_candidate_id_mismatch()
        test_n4_candidate_digest_mismatch()
        test_n5_evidence_hash_mismatch()
        test_n6_evidence_missing_input()
        test_n7_formal_undetermined()
        test_n8_formal_falsified()
        test_n8a_diagnostic_falsified_blocked()
        test_n8b_must_prove_conservation_broken()
        test_n9_formal_timeout()
        test_n10_coverage_below_threshold()
        test_n11_coverage_critical_holes()
        test_n12_dynamic_zero_jobs()
        test_n13_path_escape()
        test_n14_unknown_stage_and_schema_invalid()
        test_n15_missing_envelope_field()
        test_n16_evidence_list_arity()
        test_n17_incomplete_terminal_stage_set()
        test_n18_stale_stage_candidate()
        test_n19_requirement_closure_conservation()
    finally:
        for d in _tmpdirs:
            shutil.rmtree(d, ignore_errors=True)

    passed = sum(1 for _n, ok, _d in _results if ok)
    total = len(_results)
    print(f"\nTOTAL: {passed}/{total} checks passed")
    failed = [n for n, ok, _d in _results if not ok]
    if failed:
        print("FAILED: " + ", ".join(failed))
    return 0 if passed == total else 1


if __name__ == "__main__":
    raise SystemExit(main())
